require "./config/application"; puts "APP"; Rails.application.initialize!; puts "INIT"; p Rails.version, Rails.application.routes.routes.size
