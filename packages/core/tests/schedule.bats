#!/usr/bin/env bats
# lib/anfs/schedule.sh: a resource's schedule (cxm's context.schedule, rsm's reports: schedule)
# and whether it is due. Run: bats packages/core/tests/schedule.bats </dev/null

setup() {
  LIB="$(cd "$BATS_TEST_DIRNAME/../../../distro/lib/anfs" && pwd)"
  export TZ='<+08>-8'
  # shellcheck source=/dev/null
  source "$LIB/schedule.sh"
  NOW=1797285600   # Tue 2026-12-15 06:00 +08
}

@test "valid: none, every, daily, weekly; not hourly, 25:00, every 5s" {
  for s in "" none "every 15m" "every 6h" "every 1d" "daily 06:00" "daily 23:59" "weekly mon 06:00"; do
    anfs_schedule_valid "$s" || { echo "refused: $s"; false; }
  done
  for s in hourly "daily 25:00" "daily 6:00" "every 5s" "weekly monday 06:00" "every 6 h"; do
    ! anfs_schedule_valid "$s" || { echo "taken: $s"; false; }
  done
}

@test "due: never run; daily after its time and once; weekly by its day; every by its length; none never" {
  anfs_schedule_due "daily 06:00" "$NOW" 0
  ! anfs_schedule_due "daily 06:00" "$NOW" "$NOW"
  ! anfs_schedule_due "daily 06:00" $(( NOW + 3600 )) "$NOW"
  anfs_schedule_due "daily 06:00" $(( NOW + 86400 )) "$NOW"
  ! anfs_schedule_due "daily 07:00" "$NOW" $(( NOW - 3600 ))   # 07:00 fell due yesterday, before the last run
  anfs_schedule_due "daily 07:00" "$NOW" $(( NOW - 86400 ))
  # Tuesday 06:00: weekly mon fell due yesterday
  anfs_schedule_due_at "weekly mon 06:00" "$NOW" 0
  [ "$REPLY" -eq $(( NOW - 86400 )) ]
  ! anfs_schedule_due "weekly mon 06:00" "$NOW" $(( NOW - 3600 ))
  anfs_schedule_due "weekly tue 06:00" "$NOW" $(( NOW - 3600 ))
  ! anfs_schedule_due "every 6h" "$NOW" $(( NOW - 3600 ))
  anfs_schedule_due "every 6h" "$NOW" $(( NOW - 6 * 3600 ))
  ! anfs_schedule_due none "$NOW" 0
  ! anfs_schedule_due "" "$NOW" 0
}
