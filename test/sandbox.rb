require "fileutils"
require "open3"
require "rbconfig"

class Sandbox
  SETUP = <<~SHELL
    set -e
    root=$1
    shift
    mount -t tmpfs none "$root"
    mkdir "$root/dev" "$root/proc" "$root/tmp" "$root/pids"
    chmod 1777 "$root/tmp"
    mount --rbind /dev "$root/dev"
    mount -t proc proc "$root/proc"
    while [ "$1" != -- ]; do
      if [ -L "$1" ]; then
        cp -P "$1" "$root$1"
      else
        mkdir -p "$root$1"
        mount --bind -o ro "$1" "$root$1"
        mount -o remount,bind,ro "$root$1"
      fi
      shift
    done
    shift
    while [ "$1" != -- ]; do
      if [ -d "$root$1" ]; then mount -t tmpfs none "$root$1"; elif [ -e "$root$1" ]; then mount --bind "$root/dev/null" "$root$1"; fi
      shift
    done
    shift
    for path in "$@"; do
      mkdir -p "$root$path"
      mount --bind "$path" "$root$path"
    done
    mkdir -p "$root$HOME"
    touch "$root/ready"
    exec chroot "$root" sleep infinity
  SHELL
  ENTER = "echo $$ > \"/pids/$1\"; cd \"$2\"; shift 2; exec \"$@\""
  PATIENCE = 30

  attr_reader :init

  def self.open(root, visible, hidden: rubies)
    FileUtils.mkdir_p(root)
    pid = Process.spawn("unshare", *("--map-root-user" unless Process.uid.zero?), "--mount", "--pid", "--fork", "--kill-child", "--propagation", "private", "sh", "-c", SETUP, "sh", root, *system_directories, "--", *hidden, "--", *visible)
    init = wait { child(pid) }
    wait { File.exist?("/proc/#{init}/root/ready") }
    yield new(init)
  ensure
    if pid
      Process.kill("KILL", pid)
      Process.wait(pid)
    end
  end

  def self.system_directories = ["/usr", "/bin", "/sbin", "/lib", "/lib64", "/etc"].select { |path| File.exist?(path) || File.symlink?(path) }

  def self.rubies
    patterns = system_directories.reject { |path| File.symlink?(path) }.map { |path| "#{path}/**/{,lib}ruby*" }
    Dir.glob(patterns).sort
  end

  def self.child(pid) = File.read("/proc/#{pid}/task/#{pid}/children").split.first&.to_i

  def self.wait
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + PATIENCE
    loop do
      found = yield
      return found if found
      raise "the sandbox does not start" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline

      sleep(0.005)
    rescue Errno::ENOENT, Errno::ESRCH
      raise "the sandbox ended"
    end
  end

  def initialize(init) = @init = init

  def command(name, directory, *command)
    ["/usr/bin/env", "nsenter", *("--user" unless Process.uid.zero?), "--target", @init.to_s, "--mount", "--pid", "--root", "--wdns=/", "--", "/bin/sh", "-c", ENTER, "sh", name, directory, *command]
  end

  def pid(name)
    file = "/proc/#{@init}/root/pids/#{name}"
    self.class.wait { File.exist?(file) && File.read(file)[/\A\d+$/] }.to_i.tap { File.delete(file) }
  end

  def outer(pid)
    space = File.readlink("/proc/#{@init}/ns/pid")
    Dir.children("/proc").grep(/\A\d+\z/).find do |one|
      File.readlink("/proc/#{one}/ns/pid") == space && File.read("/proc/#{one}/status")[/^NSpid:.*\t(\d+)$/, 1].to_i == pid
    rescue Errno::ENOENT, Errno::ESRCH, Errno::EACCES
      false
    end&.to_i
  end

  def signal(name, pid) = system(*command("signal", "/", "sh", "-c", "kill -#{name} #{pid}"))
end
