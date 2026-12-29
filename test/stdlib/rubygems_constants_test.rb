require_relative "check"
ENV["BUNDLE_GEMFILE"] = File.join(__dir__, "bundler_require_fixtures/Gemfile") if RUBY_DESCRIPTION.start_with?("ruby")
require "bundler/setup"
require "rubygems"
require "stringio"

class DeprecatedSample
  extend Gem::Deprecate

  def old(value)
    value * 2
  end
  deprecate :old, :fresh, 2099, 1

  def gone
    :gone
  end
  deprecate :gone, :none, 2099, 12
end

{
  "Gem::AtomicFileWriter" => Class,
  "Gem::BUNDLED_GEMS" => Module,
  "Gem::ContentAddress" => Module,
  "Gem::BasicSpecification" => Class,
  "Gem::CIDetector" => Module,
  "Gem::CommandLineError" => Class,
  "Gem::ConflictError" => Class,
  "Gem::DEFAULT_HOST" => String,
  "Gem::DEFAULT_SOURCE_DATE_EPOCH" => Integer,
  "Gem::Dependency" => Class,
  "Gem::DependencyError" => Class,
  "Gem::DependencyList" => Class,
  "Gem::DependencyRemovalException" => Class,
  "Gem::DependencyResolutionError" => Class,
  "Gem::Deprecate" => Module,
  "Gem::DocumentError" => Class,
  "Gem::EndOfYAMLException" => Class,
  "Gem::ErrorReason" => Class,
  "Gem::Exception" => Class,
  "Gem::FilePermissionError" => Class,
  "Gem::FormatException" => Class,
  "Gem::GEM_DEP_FILES" => Array,
  "Gem::GemNotFoundException" => Class,
  "Gem::GemNotInHomeException" => Class,
  "Gem::InstallError" => Class,
  "Gem::Installer" => Class,
  "Gem::InvalidSpecificationException" => Class,
  "Gem::LoadError" => Class,
  "Gem::Licenses" => Class,
  "Gem::MARSHAL_SPEC_DIR" => String,
  "Gem::MissingSpecError" => Class,
  "Gem::MissingSpecVersionError" => Class,
  "Gem::NameTuple" => Class,
  "Gem::OperationNotSupportedError" => Class,
  "Gem::PathSupport" => Class,
  "Gem::Platform" => Class,
  "Gem::PlatformMismatch" => Class,
  "Gem::REPOSITORY_DEFAULT_GEM_SUBDIRECTORIES" => Array,
  "Gem::REPOSITORY_SUBDIRECTORIES" => Array,
  "Gem::RUBYGEMS_DIR" => String,
  "Gem::RemoteError" => Class,
  "Gem::RemoteInstallationCancelled" => Class,
  "Gem::RemoteInstallationSkipped" => Class,
  "Gem::RemoteSourceException" => Class,
  "Gem::RequestSet" => Class,
  "Gem::Requirement" => Class,
  "Gem::Resolver" => Class,
  "Gem::RubyVersionMismatch" => Class,
  "Gem::RuntimeRequirementNotMetError" => Class,
  "Gem::Source" => Class,
  "Gem::SourceFetchProblem" => Class,
  "Gem::SourceList" => Class,
  "Gem::SpecificGemNotFoundException" => Class,
  "Gem::Specification" => Class,
  "Gem::SpecificationPolicy" => Class,
  "Gem::SpecificationRecord" => Class,
  "Gem::StubSpecification" => Class,
  "Gem::SystemExitException" => Class,
  "Gem::TargetRbConfig" => Class,
  "Gem::UninstallError" => Class,
  "Gem::UnknownCommandError" => Class,
  "Gem::UnknownCommandSpellChecker" => Class,
  "Gem::UnsatisfiableDependencyError" => Class,
  "Gem::Util" => Module,
  "Gem::VERSION" => String,
  "Gem::VerificationError" => Class,
  "Gem::Version" => Class,
  "Gem::WIN_PATTERNS" => Array,
  "Gem::WebauthnVerificationError" => Class,
}.each do |name, expected|
  constant = name.delete_prefix("Gem::")
  check("#{name} is defined as #{expected}", expected) { Gem.const_get(constant).class }
end

puts "Gem::DEFAULT_HOST #{Gem::DEFAULT_HOST.inspect}"
puts "Gem::DEFAULT_SOURCE_DATE_EPOCH #{Gem::DEFAULT_SOURCE_DATE_EPOCH.inspect}"
puts "Gem::GEM_DEP_FILES #{Gem::GEM_DEP_FILES.inspect}"
puts "Gem::MARSHAL_SPEC_DIR #{Gem::MARSHAL_SPEC_DIR.inspect}"
puts "Gem::REPOSITORY_DEFAULT_GEM_SUBDIRECTORIES #{Gem::REPOSITORY_DEFAULT_GEM_SUBDIRECTORIES.inspect}"
puts "Gem::REPOSITORY_SUBDIRECTORIES #{Gem::REPOSITORY_SUBDIRECTORIES.inspect}"
puts "Gem::RUBYGEMS_DIR #{Gem::RUBYGEMS_DIR.inspect}"
puts "Gem::WIN_PATTERNS #{Gem::WIN_PATTERNS.map(&:source).inspect}"
check("Gem::WIN_PATTERNS matches a Windows platform", [true, false]) { [Gem::WIN_PATTERNS.any? { |pattern| "x64-mingw-ucrt".match?(pattern) }, Gem::WIN_PATTERNS.any? { |pattern| "arm64-darwin-25".match?(pattern) }] }
check("Gem::RUBYGEMS_DIR holds rubygems.rb", true) { File.file?(File.join(Gem::RUBYGEMS_DIR, "rubygems.rb")) }
check("Gem::Specification superclass", Gem::BasicSpecification) { Gem::Specification.superclass }
check("Gem::StubSpecification superclass", Gem::BasicSpecification) { Gem::StubSpecification.superclass }
check("Gem::LoadError superclass", LoadError) { Gem::LoadError.superclass }
check("Gem::MissingSpecError superclass", Gem::LoadError) { Gem::MissingSpecError.superclass }
check("Gem::InstallError superclass", Gem::Exception) { Gem::InstallError.superclass }
check("Gem::Exception superclass", RuntimeError) { Gem::Exception.superclass }
check("Gem::LOADED_SPECS_MUTEX synchronizes", 1) { Gem::LOADED_SPECS_MUTEX.synchronize { 1 } }
check("Gem::Platform::RUBY", "ruby") { Gem::Platform::RUBY }

def capture_stderr
  original = $stderr
  $stderr = StringIO.new
  yield
  $stderr.string
ensure
  $stderr = original
end

sample = DeprecatedSample.new
line = __LINE__ + 1
warning = capture_stderr { sample.old(21) }
check("Gem::Deprecate#deprecate keeps the result", 42) { sample.old(21) }
check("Gem::Deprecate#deprecate warns with the replacement and the caller", "NOTE: DeprecatedSample#old is deprecated; use fresh instead. It will be removed on or after 2099-01.\nDeprecatedSample#old called from #{__FILE__}:#{line}.\n") { warning }
check("Gem::Deprecate#deprecate with no replacement", "NOTE: DeprecatedSample#gone is deprecated with no replacement. It will be removed on or after 2099-12.\nDeprecatedSample#gone called from #{__FILE__}:#{__LINE__}.\n") { capture_stderr { sample.gone } }
check("Gem::Deprecate.skip_during silences the warning", ["", 42]) do
  result = nil
  output = capture_stderr { Gem::Deprecate.skip_during { result = sample.old(21) } }
  [output, result]
end
check("Gem::Deprecate.skip is restored after skip_during", false) { Gem::Deprecate.skip }
check("Gem::Deprecate#deprecate on a module extended with it", ["NOTE: Object#old is deprecated with no replacement. It will be removed on or after 2099-01.\nObject#old called from #{__FILE__}:#{__LINE__ + 6}.\n", :value]) do
  holder = Module.new.extend(Gem::Deprecate)
  holder.module_eval { def old; :value; end }
  holder.deprecate :old, :none, 2099, 1
  object = Object.new.extend(holder)
  result = nil
  output = capture_stderr { result = object.old }
  [output, result]
end
check_finish
