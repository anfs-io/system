# The synthetic store of dsm's tests (synth.bash: synth_store <n>), for wim's at scale
# shellcheck source=/dev/null
source "${DSM_TEST_PKG:-$BATS_TEST_DIRNAME/../../dsm}/tests/synth.bash"
# the units' generated lists, as wim writes them (synth_store's last commit)
synth_render() { wim unit render; }
