require "rbconfig"

unless system(RbConfig.ruby, File.join(__dir__, "check.rb"), out: :err)
  warn "check A did not pass, so nothing else starts"
  exit(1)
end
