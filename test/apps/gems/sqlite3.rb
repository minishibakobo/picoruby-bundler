require "sqlite3"
require "tempfile"
db = SQLite3::Database.new(":memory:")
db.execute_batch("create table t (id integer primary key, name text, size real, data blob); create unique index i on t (name);")
db.execute("insert into t (name, size, data) values (?, ?, ?)", ["é日本", 1.5, SQLite3::Blob.new("\x00\xff".b)])
db.execute("insert into t (name, size) values (:name, :size)", { "name" => "b", "size" => nil })
p db.last_insert_row_id, db.changes, db.execute("select * from t order by id"), db.get_first_value("select count(*) from t")
p db.execute("select data from t").first.first.encoding, db.execute("select name from t").first.first.encoding
db.results_as_hash = true
p db.execute("select id, name from t order by id")
db.results_as_hash = false
statement = db.prepare("select name, id from t where id > ?")
statement.bind_param(1, 0)
p statement.columns, statement.types, statement.map { |row| row }
statement.close
p statement.closed?, db.execute2("select 1 as one"), db.query("select 5, 'x'").to_a
begin
  db.transaction { db.execute("insert into t (name) values ('c')"); raise IOError }
rescue IOError
  p db.get_first_value("select count(*) from t")
end
db.transaction { db.execute("insert into t (name) values ('c')") }
begin
  db.execute("insert into t (name) values ('c')")
rescue SQLite3::ConstraintException => error
  p error.class, error.code
end
begin
  db.execute("select from")
rescue SQLite3::SQLException => error
  p error.class
end
db.create_function("twice", 1) { |function, value| function.result = value * 2 }
p db.get_first_value("select twice(21)")
db.create_aggregate("total_size", 1) { step { |function, value| function[:sum] = function[:sum].to_i + value.to_i }; finalize { |function| function.result = function[:sum] } }
p db.get_first_value("select total_size(id) from t")
db.collation("backward", Class.new { def compare(a, b) = b <=> a }.new)
p db.execute("select name from t order by name collate backward").flatten
[2**63 - 1, -2**63, 2**63, -2**63 - 1, 2**64, -2**64].each { |value| p((db.get_first_value("select ?", value) rescue $!.class)) }
p db.get_first_value("select ?", 2**40), db.get_first_value("select ?", -1.25)
db.busy_timeout = 100
Tempfile.create("sqlite") do |file|
  other = SQLite3::Database.new(file.path)
  other.execute("create table u (a)")
  other.execute("insert into u values (1)")
  copy = SQLite3::Database.new(":memory:")
  backup = SQLite3::Backup.new(copy, "main", other, "main")
  p backup.step(-1), backup.finish, copy.execute("select * from u"), other.table_info("u").size
  other.close
  p other.closed?
end
p db.encoding
db.close
