require "bundler/setup"
p defined?(BCrypt)
p require("bcrypt")
p require("bcrypt"), require("bcrypt/password")
Bundler.require
stored = BCrypt::Password.create("secret", cost: 4).to_s
p stored.size, stored[0, 7]
password = BCrypt::Password.new(stored)
p password == "secret", password == "nope", password.cost, password.class
p BCrypt::Engine.hash_secret("secret", "$2a$04$abcdefghijklmnopqrstuu")
begin
  BCrypt::Password.new("bad")
rescue BCrypt::Errors::InvalidHash => error
  puts "#{error.class}: #{error.message}"
end
p Gem.loaded_specs["bcrypt"].version.to_s
p $LOADED_FEATURES.count { |feature| feature.end_with?("bcrypt/password.rb") } <= 1
