require "sinatra/base"
require "json"

class App < Sinatra::Base
  set :public_folder, File.join(__dir__, "public")
  set :views, File.join(__dir__, "views")
  enable :sessions
  set :session_secret, "x" * 64

  get "/" do
    "hello from #{RUBY_ENGINE} #{RUBY_VERSION}"
  end

  get "/hello/:name" do
    "hello #{params[:name]}"
  end

  post "/echo" do
    params[:message].to_s
  end

  get "/redirect" do
    redirect "/hello/redirected"
  end

  get "/halt" do
    halt 403, "forbidden"
  end

  get "/erb/:name" do
    @name = params[:name]
    erb :hello
  end

  get "/json" do
    content_type :json
    JSON.generate(engine: RUBY_ENGINE, list: [1, 2, 3])
  end

  get "/count" do
    session[:count] = session[:count].to_i + 1
    "count #{session[:count]}"
  end

  not_found do
    "nothing here"
  end
end

run App
