# frozen_string_literal: true

# Runs a ui plugin's tests in one process (bin/plugin-test): ruby -I test test/run_plugin.rb <plugin
# dir> [minitest options]; its test/ is on the load path, beside the ui's (plugin_helper)
dir = ARGV.shift or abort "usage: ruby -I test test/run_plugin.rb <plugin dir> [minitest options]"
$LOAD_PATH.unshift(File.join(File.expand_path(dir), "test"))
Dir[File.join(File.expand_path(dir), "test", "**", "*_test.rb")].each { require it }
