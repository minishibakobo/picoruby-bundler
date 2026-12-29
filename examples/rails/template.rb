inject_into_file "Gemfile", "\nplugin \"bundler-picoruby\", git: \"https://github.com/minishibakobo/picoruby-bundler\"\n", after: /^source .*\n/

inject_into_file "bin/rails", after: /^APP_PATH = .*\n/ do
  <<~RUBY
    if RUBY_DESCRIPTION.start_with?("ruby ") && %w[server s].include?(ARGV.first)
      ENV["BUNDLE_GEMFILE"] ||= File.expand_path("../Gemfile", __dir__)
      exec("bundle", "picoruby", "exec", File.expand_path(__FILE__), *ARGV)
    end
  RUBY
end
