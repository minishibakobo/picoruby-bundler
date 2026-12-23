require_relative '../picoruby-cruby-api/extension'

MRuby::Gem::Specification.new('picoruby-sqlite3-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'Sqlite3Native, the C extension of the sqlite3 gem on mruby, with the SQLite that picoruby-sqlite3 bundles'

  spec.add_dependency 'picoruby-cruby-api', gemdir: File.expand_path('../picoruby-cruby-api', __dir__)
  spec.add_conflict 'picoruby-sqlite3'

  version = '2.11.0'
  sources = CRubyExtension.unpack(spec, 'sqlite3', version, '2f573986b198efd55373261934ca2e0c13e2eae8703d6e751bd13b3f531f6047')
  sqlite = Dir.glob("#{MRUBY_ROOT}/mrbgems/picoruby-sqlite3/lib/sqlite-amalgamation-*").max

  cc.defines << %(SQLITE3_NATIVE_VERSION=\\"#{version}\\")
  cc.defines << 'USING_PACKAGED_LIBRARIES' << 'HAVE_TYPE_SQLITE3_INT64' << 'HAVE_TYPE_SQLITE3_UINT64'
  cc.defines.concat(%w[RB_ENC_INTERNED_STR_CSTR RB_ENC_INTERNED_STR RB_PROC_ARITY RB_INTEGER_PACK].map { |name| "HAVE_#{name}" })
  cc.defines.concat(%w[
    INITIALIZE BACKUP_INIT COLUMN_DATABASE_NAME ENABLE_LOAD_EXTENSION LOAD_EXTENSION OPEN_V2 PREPARE_V2 DB_NAME ERROR_OFFSET SERIALIZE DESERIALIZE
  ].map { |name| "HAVE_SQLITE3_#{name}" })
  cc.defines << 'SQLITE_DEFAULT_WAL_SYNCHRONOUS=1' << 'SQLITE_USE_URI=1' << 'SQLITE_ENABLE_DBPAGE_VTAB=1' << 'SQLITE_ENABLE_DBSTAT_VTAB=1' << 'SQLITE_ENABLE_FTS5=1' << 'SQLITE_ENABLE_COLUMN_METADATA=1'
  cc.include_paths << sqlite
  cc.include_paths << "#{sources}/ext/sqlite3"
  CRubyExtension.compile(spec, sqlite, 'sqlite3.c')
  CRubyExtension.compile(spec, sources, 'ext/sqlite3/*.c')
end
