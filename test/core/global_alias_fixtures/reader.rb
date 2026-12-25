$global_alias_old = 1
alias $global_alias_new $global_alias_old
alias $global_alias_second $global_alias_new

module GlobalAliasReader
  def self.value = $global_alias_new

  def self.assign(value)
    $global_alias_new = value
    $global_alias_old
  end

  def self.second = $global_alias_second

  def self.names
    ["#$global_alias_new", :$global_alias_new, '$global_alias_new', %i[$global_alias_new]]
  end

  def self.error_info
    raise "é"
  rescue
    [$ERROR_INFO.message, $ERROR_INFO.equal?($!)]
  end

  def self.match(text)
    text =~ /(b)(c)/
    [$LAST_MATCH_INFO[0], $MATCH, $PREMATCH, $POSTMATCH, $LAST_PAREN_MATCH]
  end

  def self.child_status
    `exit 3`
    $CHILD_STATUS.exitstatus
  end

  def self.pid = $PID
  def self.default_output = $DEFAULT_OUTPUT
  def self.greater = $>
  def self.short_names = [$PROGRAM_NAME == $0, $-I.equal?($LOAD_PATH), $-v, $-w, $-d, $-0]
  def self.line = __LINE__
end
