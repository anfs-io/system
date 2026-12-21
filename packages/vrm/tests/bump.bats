#!/usr/bin/env bats
# vrm bump (the X.Y.0-dev.N pre-release between releases), and vrm's piece of core's git hook
# runner (pre-push: the bump, in a repo a release names as a part; nothing elsewhere). core/anfs's
# own pieces are packages/anfs/tests/hooks.bats's. Run: bats packages/vrm/tests/bump.bats </dev/null

load helper
setup() { vrm_setup; acme_release; }

ver() { sed -n 's/^version: //p' "$HOME/$1"; }

@test "bump in the part that holds the definition: what changed and the definition take the next pre-release, one commit" {
  cd $HOME/mine
  git push -q origin main
  commit_at mine 7200 "app: more" packages/app/more.sh 'more\n'
  run vrm bump -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"releases/acme/release.yml"*"would set"*"0.2.0-dev.2"* ]]
  [ "$(ver mine/releases/acme/release.yml)" = 0.2.0-dev.1 ]
  run vrm bump
  [ "$status" -eq 0 ]
  [ "$(ver mine/releases/acme/release.yml)" = 0.2.0-dev.2 ]
  [ "$(ver mine/packages/app/package.yml)" = 0.2.0-dev.2 ]
  [ "$(ver mine/packages/acmed/package.yml)" = 0.2.0-dev.1 ]
  [ "$(git log -1 --format=%s)" = "versions: release acme 0.2.0-dev.2, packages/app 0.2.0-dev.2" ]
  [ -z "$(git status --porcelain --untracked-files=no)" ]
  # pushed, nothing more to bump
  git push -q origin main
  run vrm bump
  [[ "$output" == *"nothing to bump"* ]]
}

@test "bump after a release: the next minor's first pre-release; a version raised by hand in the range is kept" {
  cd $HOME/mine
  # as freeze leaves it: the definition and every definition at 0.2.0, pushed
  sed -i.bak 's/^version: .*/version: 0.2.0/' releases/acme/release.yml packages/app/package.yml packages/acmed/package.yml
  rm -f releases/acme/*.bak packages/*/*.bak
  git commit -q -am "release acme 0.2.0: versions"
  git push -q origin main
  commit_at mine 7200 "app: next" packages/app/next.sh 'next\n'
  vrm bump
  [ "$(ver mine/releases/acme/release.yml)" = 0.3.0-dev.1 ]
  [ "$(ver mine/packages/app/package.yml)" = 0.3.0-dev.1 ]
  git push -q origin main
  # the release manager raises the definition by hand; a definition changed with it takes it
  sed -i.bak 's/^version: .*/version: 1.0.0-dev.1/' releases/acme/release.yml && rm -f releases/acme/*.bak
  git commit -q -am "acme: 1.0 next"
  commit_at mine 7300 "acmed: more" packages/acmed/more.sh 'more\n'
  vrm bump
  [ "$(ver mine/releases/acme/release.yml)" = 1.0.0-dev.1 ]
  [ "$(ver mine/packages/acmed/package.yml)" = 1.0.0-dev.1 ]
  [ "$(git log -1 --format=%s)" = "versions: packages/acmed 1.0.0-dev.1" ]
}

@test "bump after a release whose definition moved into the range: a released version is not raised by hand" {
  cd $HOME/mine
  # released at 0.2.0 and tagged, with the definition somewhere else (core's old root release.yml)
  sed -i.bak 's/^version: .*/version: 0.2.0/' releases/acme/release.yml packages/app/package.yml packages/acmed/package.yml
  rm -f releases/acme/*.bak packages/*/*.bak
  git mv releases/acme/release.yml old-release.yml
  git commit -q -am "release acme 0.2.0: versions"
  git tag -a v0.2.0 -m v0.2.0
  git push -q origin main
  # the move into releases/ comes in the range, still at 0.2.0
  git mv old-release.yml releases/acme/release.yml
  git commit -q -m "acme: the release definition moves"
  commit_at mine 7200 "app: next" packages/app/next.sh 'next\n'
  vrm bump
  [ "$(ver mine/releases/acme/release.yml)" = 0.3.0-dev.1 ]
  [ "$(ver mine/packages/app/package.yml)" = 0.3.0-dev.1 ]
}

@test "bump in a part that does not hold the definition: what changed takes the release's current pre-release" {
  cd $HOME/spaces/acme/events
  commit_at spaces/acme/events 3000 "a package" packages/spec/package.yml 'version: 0.1.0\n'
  git push -q origin main
  commit_at spaces/acme/events 7200 "spec: more" packages/spec/more.md 'more\n'
  vrm bump
  [ "$(ver spaces/acme/events/packages/spec/package.yml)" = 0.2.0-dev.1 ]
  [ "$(ver mine/releases/acme/release.yml)" = 0.2.0-dev.1 ]
}

@test "bump: a repo no release names is left alone" {
  git init -q -b main $HOME/other
  commit_at other 0 "start" packages/x/package.yml 'version: 0.1.0\n'
  git init -q --bare -b main "$REMOTES/acme/other.git"
  git -C $HOME/other remote add origin "$REMOTES/acme/other.git"
  git -C $HOME/other push -q origin main
  commit_at other 60 "x" packages/x/x.sh 'x\n'
  cd $HOME/other
  run vrm bump
  [ "$status" -eq 0 ]
  [[ "$output" == *"no release names acme/other as a part"* ]]
  [ "$(ver other/packages/x/package.yml)" = 0.1.0 ]
}

@test "the hook runner: vrm's pre-push piece bumps a part and refuses the push; pushed again, it goes" {
  cd $HOME/mine
  git push -q origin main
  git config core.hooksPath "$RUNNER"
  commit_at mine 7200 "app: more" packages/app/more.sh 'more\n'
  run git push origin main
  [ "$status" -ne 0 ]
  [[ "$output" == *"bumped: push again"* ]]
  [ "$(git log -1 --format=%s)" = "versions: release acme 0.2.0-dev.2, packages/app 0.2.0-dev.2" ]
  run git push -q origin main
  [ "$status" -eq 0 ]
  [ "$(in_remote core main releases/acme/release.yml | sed -n 's/^version: //p')" = 0.2.0-dev.2 ]
  # git config vrm.bump off: the piece does nothing
  git config vrm.bump off
  commit_at mine 7300 "app: again" packages/app/again.sh 'again\n'
  run git push -q origin main
  [ "$status" -eq 0 ]
  [ "$(ver mine/packages/app/package.yml)" = 0.2.0-dev.2 ]
}
