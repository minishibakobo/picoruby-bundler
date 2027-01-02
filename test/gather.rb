require "tmpdir"
require_relative "apps/cruby"

Inputs.apps.each do |app|
  Inputs.judged("the RubyGems of #{app}") do
    Dir.mktmpdir do |work|
      _, versions, _, cruby = by_cruby(work, app, Index::SOURCE, "--- {}\n")
      FileUtils.mkdir_p(Inputs::PUBLISHED)
      packages = Dir.glob(File.join(cruby, "home", "cache", "*.gem"))
      FileUtils.cp(packages, Inputs::PUBLISHED)
      whole = Inputs.closure(versions)
      Inputs.fetch(whole, File.join(work, "rubygems"))
      "#{packages.size} as CRuby installs them, #{whole.size} as source"
    end
  end
end
