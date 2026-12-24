module Sqlite3Busy
  module Database
    def busy_handler(callable = nil, &block)
      @__busy_handler = callable || block
      return super(nil) unless @__busy_handler
      super() do |count|
        next @__busy_handler.call(count) unless @__busy_outside
        @__busy = true
        false
      end
    end

    def __wait_while_busy
      return yield if @__busy_handler.nil? || @__busy_outside
      count = 0
      begin
        @__busy = false
        @__busy_outside = true
        yield
      rescue SQLite3::BusyException
        @__busy_outside = false
        raise if !@__busy || @__busy_handler.call(count) == false
        count += 1
        retry
      ensure
        @__busy_outside = false
      end
    end
  end

  module Statement
    def step = @connection.__wait_while_busy { super }

    def to_a = @connection.__wait_while_busy { super }

    private

    def to_a_hash = @connection.__wait_while_busy { super }
  end
end

CRubyFeatures.register("sqlite3/sqlite3_native") do
  Sqlite3Native.load
  SQLite3::Database.prepend(Sqlite3Busy::Database)
  SQLite3::Statement.prepend(Sqlite3Busy::Statement)
end
