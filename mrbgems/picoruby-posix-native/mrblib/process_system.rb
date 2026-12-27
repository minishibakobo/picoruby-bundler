module CRubyCoreProcess
  SHELL_CHARACTERS = "*?{}[]<>()~&|\\$;'`\"\n#=%"
  SHELL_WORDS = %w[. : break continue eval exec exit export readonly return set shift times trap unset ! case do done elif else esac fi for if in then until while]

  def self.executable?(program)
    if program.include?("/")
      File.file?(program) && File.executable?(program)
    else
      (ENV["PATH"] || "").split(":").any? do |directory|
        candidate = File.join(directory, program)
        File.file?(candidate) && File.executable?(candidate)
      end
    end
  end

  def self.failure_for(program, directory)
    return Errno::ENOENT if program.empty?
    if program.include?("/")
      program = File.expand_path(program, directory) if directory
      return Errno::ENOENT unless File.exist?(program)
      Errno::EACCES unless File.file?(program) && File.executable?(program)
    else
      Errno::ENOENT unless executable?(program)
    end
  end

  def self.check(program, directory = nil)
    return if program.nil?
    failure = failure_for(program, directory)
    return unless failure
    `exit 127`
    raise failure.new(program)
  end

  def self.plain_string?(command)
    return false if command.each_char.any? { SHELL_CHARACTERS.include?(it) }
    !SHELL_WORDS.include?(command.split(" ").first)
  end

  def self.check_string(command, directory = nil)
    check(command.split(" ").first || "", directory) if plain_string?(command)
  end

  def self.env_prefix(env)
    prefix = ""
    env.each do |name, value|
      prefix += value.nil? ? "unset #{name}; " : "export #{name}=#{__system_quote(value)}; "
    end
    prefix
  end

  def self.command_line(args)
    return args[0] if args.size == 1 && String === args[0]
    args.map { __system_quote(Array === it ? it[0] : it) }.join(" ")
  end

  def self.pgroup(value)
    return nil if value.nil? || value == false
    return 0 if value == true
    value = CRubyCoreConvert.int(value)
    raise ArgumentError, "negative process group ID : #{value}" if value < 0
    value
  end

  def self.stream_index(key)
    case key
    when :in, 0 then 0
    when :out, 1 then 1
    when :err, 2 then 2
    else
      raise ArgumentError, "unsupported spawn redirect: #{key.inspect}" unless key.respond_to?(:fileno) && (0..2).include?(key.fileno)
      key.fileno
    end
  end

  def self.source(stream, value, opened)
    case value
    when Integer then value
    when :in, :out, :err then stream_index(value)
    when String
      file = File.open(value, stream == 0 ? "r" : "w")
      opened << file
      file.fileno
    when Array
      raise ArgumentError, "unsupported spawn redirect: #{value.inspect}" unless String === value[0]
      file = File.open(*value)
      opened << file
      file.fileno
    else
      raise ArgumentError, "unsupported spawn redirect: #{value.inspect}" unless value.respond_to?(:fileno)
      CRubyCoreCoio.set_nonblock(value, false) if IO === value
      value.fileno
    end
  end

  def self.redirects(options, opened)
    fds = [0, 1, 2]
    children = []
    options.each do |key, value|
      next if key == :chdir || key == :pgroup || key == :unsetenv_others
      raise ArgumentError, "unsupported spawn option: #{key.inspect}" if key.is_a?(Symbol) && ![:in, :out, :err].include?(key)
      (Array === key ? key : [key]).each do |one|
        stream = stream_index(one)
        if Array === value && value[0] == :child
          children << [stream, stream_index(value[1])]
        else
          fds[stream] = source(stream, value, opened)
        end
      end
    end
    children.each { |stream, target| fds[stream] = fds[target] }
    fds
  end

  def self.popen_directory(options)
    directory = options.delete(:chdir)
    raise Errno::ENOENT, directory.to_s if directory && !File.directory?(directory)
    directory
  end

  def self.popen_redirects(options, opened)
    return "" unless options.key?(:err)
    value = options.delete(:err)
    return "exec 2>&1; " if value == [:child, :out]
    options[:err] = source(2, value, opened)
    ""
  end

  def self.outcome(status)
    return "exit #{status.exitstatus}" unless status.signaled?
    "SIG#{Signal.signame(status.termsig)} (signal #{status.termsig})#{" (core dumped)" if status.coredump?}"
  end

  def self.spawn(*args)
    options = args.last.is_a?(Hash) ? args.pop : {}
    env = args.first.is_a?(Hash) ? args.shift : {}
    raise ArgumentError, "wrong number of arguments (given 0, expected 1+)" if args.empty?
    command = command_line(args)
    string = args.size == 1 && String === args[0]
    program = Array === args.first ? args.first.first : args.first
    directory = options[:chdir]
    raise Errno::ENOENT, directory.to_s if directory && !File.directory?(directory)
    if string
      check_string(command, directory)
    elsif String === program
      check(program, directory)
    end
    env = ENV.keys.to_h { [it, nil] }.merge(env) if options[:unsetenv_others]
    group = pgroup(options[:pgroup])
    opened = []
    STDOUT.flush
    STDERR.flush
    begin
      fds = redirects(options, opened)
      merged = fds[1] > 2 && fds[1] == fds[2]
      fds[2] = 2 if merged
      shell = merged ? "exec 2>&1; " : ""
      shell += env_prefix(env)
      shell += "cd #{__system_quote(directory)} || exit 1; " if directory
      shell += "exec " if !string || plain_string?(command)
      PosixNative.spawn(shell + command, fds[0], fds[1], fds[2], group)
    ensure
      opened.each(&:close)
    end
  end
end

module Kernel
  private

  def system(*args)
    options = args.last.is_a?(Hash) ? args.pop.dup : {}
    raising = options.delete(:exception)
    begin
      pid = Process.spawn(*args, options)
    rescue SystemCallError
      raise if raising
      return nil
    end
    _, status = Process.waitpid2(pid)
    success = status.success? || false
    raise RuntimeError, "Command failed with #{CRubyCoreProcess.outcome(status)}: #{args.find { !it.is_a?(Hash) }}" if raising && !success
    success
  end

  def __system_quote(text) = "'" + text.to_s.gsub("'", "'\\\\''") + "'"
end

class IO
  class << self
    alias __popen_command_string popen
    alias __popen_without_tick _popen

    def _popen(*args, **opts)
      io = __popen_without_tick(*args, **opts)
      PosixNative.resume_tick if io.nil?
      io
    end

    def popen(*args, **opts, &block)
      env = args.first.is_a?(Hash) ? args.shift : {}
      command = args.shift
      if command.is_a?(Array)
        raise ArgumentError, "wrong number of arguments (given 0, expected 1+)" if command.empty?
        command = command.dup
        env = env.merge(command.shift) if command.first.is_a?(Hash)
        opts = command.pop.merge(opts) if command.last.is_a?(Hash)
        directory = CRubyCoreProcess.popen_directory(opts)
        CRubyCoreProcess.check(command.first, directory) if String === command.first
        command = command.map { __system_quote(it) }.join(" ")
      elsif command != "-"
        directory = CRubyCoreProcess.popen_directory(opts)
        CRubyCoreProcess.check_string(command, directory) if String === command
      end
      args[0] = CRubyCoreOpenFlags.to_mruby(args[0]) unless args.empty?
      opened = []
      begin
        prefix = ""
        unless command == "-"
          prefix = CRubyCoreProcess.popen_redirects(opts, opened) + CRubyCoreProcess.env_prefix(env)
          prefix += "cd #{__system_quote(directory)} || exit 1; " if directory
        end
        unless block
          io = __popen_command_string(prefix + command, *args, **opts)
          CRubyCoreCoio.set_nonblock(io, true) if io
          return io
        end
        __popen_command_string(prefix + command, *args, **opts) do |io|
          CRubyCoreCoio.set_nonblock(io, true) if io
          block.call(io)
        end
      ensure
        opened.each(&:close)
      end
    end
  end
end

module Kernel
  module_function

  def spawn(*args) = Process.spawn(*args)
end

module Process
  class << self
    alias __exec_without_env exec

    def exec(*args)
      env = args.first.is_a?(Hash) ? args.shift : {}
      args.pop if args.last.is_a?(Hash) && (args.last.keys - [:close_others]).empty?
      if args.first.is_a?(Array)
        program = args.shift.first
        CRubyCoreProcess.check(program)
        args = args.empty? ? ["/bin/sh", "-c", 'exec "$0"', program] : [program, *args]
      end
      env.each { |name, value| value.nil? ? ENV.delete(name) : ENV[name] = value }
      PosixNative.stop_tick
      begin
        __exec_without_env(*args)
      rescue Exception
        PosixNative.resume_tick
        raise
      end
    end

    alias __fork_without_tick __fork

    def _fork
      pid = __fork_without_tick
      PosixNative.resume_tick if pid == 0
      pid
    end

    def __fork = _fork

    def spawn(*args) = CRubyCoreProcess.spawn(*args)

    def setpgid(pid, pgid) = PosixNative.setpgid(pid, pgid)

    def getpgid(pid) = PosixNative.getpgid(pid)

    def getpgrp = PosixNative.getpgrp
  end
end
