def s(n) = (begin; puts "#{n}: #{yield.inspect[0, 200]}"; rescue Exception => e; puts "#{n}: #{e.class} #{e.message[0, 200]} @ #{(e.backtrace || []).first(2).join(" < ")}"; end)
require "./config/application"; Rails.application.initialize!
s("db") { ActiveRecord::Base.connection.select_value("select 1+1") }
s("tables") { ActiveRecord::Base.connection.tables }
s("up") { require "rack/mock"; r = Rack::MockRequest.new(Rails.application).get("/up", "HTTP_HOST" => "localhost"); [r.status, r.body[0, 80]] }
s("eager") { Rails.application.eager_load!; 1 }
s("test lib") { require "rails/test_help"; 1 }
