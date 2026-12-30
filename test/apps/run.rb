require_relative "../suite"

install_bundles([File.join(__dir__, "rails")])
compare(["rails"]) { |engine, _| Open3.capture2e(RbConfig.ruby, File.join(__dir__, "scenario.rb"), ENGINES.fetch(engine)) }
