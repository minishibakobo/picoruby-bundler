require "bcrypt"
password = BCrypt::Password.create("secret", cost: 4)
p password.cost, password.to_s.size, password == "secret", password == "other"
p BCrypt::Engine.hash_secret("secret", "$2a$04$abcdefghijklmnopqrstuu"), BCrypt::Password.new(password.to_s) == "secret", BCrypt::Password.valid_hash?("x")
begin
  BCrypt::Password.new("bad")
rescue BCrypt::Errors::InvalidHash => error
  p error.class
end
