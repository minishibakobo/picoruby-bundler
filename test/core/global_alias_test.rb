require_relative "check"
require "English"
require_relative "global_alias_fixtures/reader"

check("alias.of a global variable in a required file", [1, 2]) { [GlobalAliasReader.value, GlobalAliasReader.assign(2)] }
check("alias.of an alias", 2) { GlobalAliasReader.second }
check("alias.in strings and symbols", ["2", :$global_alias_new, "$global_alias_new", [:$global_alias_new]]) { GlobalAliasReader.names }
check("English.$ERROR_INFO", ["é", true]) { GlobalAliasReader.error_info }
check("English.$LAST_MATCH_INFO", ["bc", "bc", "a", "d", "c"]) { GlobalAliasReader.match("abcd") }
check("English.$CHILD_STATUS", 3) { GlobalAliasReader.child_status }
check("English.$PID", true) { GlobalAliasReader.pid == Process.pid }
check("English.$DEFAULT_OUTPUT", true) { GlobalAliasReader.default_output.equal?($stdout) }
check("alias.of $> in a required file", true) { GlobalAliasReader.greater.equal?($stdout) }
observe("alias.of $-w of the same variable") { GlobalAliasReader.short_names }
check("alias.keeps line numbers", 39) { GlobalAliasReader.line }

$global_alias_script = 1
alias $global_alias_of_script $global_alias_script
alias $global_alias_match $~
alias $global_alias_matched $&

def global_alias_matches = ("xyz" =~ /y/) && [$global_alias_match.pre_match, $global_alias_matched]

check("alias.in the main script", [1, 2, 2]) { before = $global_alias_of_script; $global_alias_of_script = 2; [before, $global_alias_script, eval("$global_alias_of_script")] }
check("alias.of $~ and $& reads the match of the method", [["x", "y"], "a"]) { "a" =~ /a/; inner = global_alias_matches; [inner, $global_alias_matched] }
check("alias.of an English name in a file compiled before English is required", "b") { eval("$MATCH") if "b" =~ /b/ }

check_finish
