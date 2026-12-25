require_relative "check"
require "bcrypt"

SALT = "$2a$04$abcdefghijklmnopqrstuu"

observe("BCrypt::Engine.hash_secret") { BCrypt::Engine.hash_secret("secret", SALT) }
observe("BCrypt::Engine.hash_secret of multibyte") { BCrypt::Engine.hash_secret("日本語", SALT) }
check("BCrypt::Engine.generate_salt", [29, true]) { salt = BCrypt::Engine.generate_salt(4); [salt.bytesize, BCrypt::Engine.valid_salt?(salt)] }
check_raises("BCrypt::Engine.hash_secret of an invalid salt", BCrypt::Errors::InvalidSalt) { BCrypt::Engine.hash_secret("secret", "nonesense") }
check("BCrypt::Password.create", [true, false, 4, "2a"]) { password = BCrypt::Password.create("secret", cost: 4); [password == "secret", password == "other", password.cost, password.version] }
check("BCrypt::Password.new", true) { BCrypt::Password.new(BCrypt::Password.create("secret", cost: 4).to_s).is_password?("secret") }
check_raises("BCrypt::Password.new of a string that is not a hash", BCrypt::Errors::InvalidHash) { BCrypt::Password.new("secret") }

check_finish
