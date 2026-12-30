require "syslog"
Syslog.open("picoruby-bundler", Syslog::LOG_PID | Syslog::LOG_NDELAY, Syslog::LOG_USER) do |log|
  p log.opened?, log.ident, log.options, log.facility, log.mask
  log.mask = Syslog::LOG_UPTO(Syslog::LOG_ERR)
  p log.mask, log.info("%s", "hidden").class
  begin
    Syslog.open
  rescue RuntimeError => error
    p error.class
  end
end
p Syslog.opened?, Syslog::LOG_ERR, Syslog.inspect
