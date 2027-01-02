require "fileutils"

module Day
  ENTER = "mount --bind \"$1\" /etc && shift && exec \"$@\""

  module_function

  def other(room, days, *command)
    FileUtils.mkdir_p(room)
    clock, etc = File.join(room, "clock.so"), File.join(room, "etc")
    system("gcc", "-w", "-shared", "-fPIC", "-DAWAY=#{days * 86_400}", "-o", clock, File.join(__dir__, "clock.c"), exception: true)
    system("cp", "-a", "/etc", etc, exception: true)
    File.write(File.join(etc, "ld.so.preload"), "#{clock}\n")
    ["unshare", *("--map-root-user" unless Process.uid.zero?), "--mount", "--propagation", "private", "sh", "-c", ENTER, "sh", etc, *command]
  end
end
