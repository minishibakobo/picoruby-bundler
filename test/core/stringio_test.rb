require_relative "check"
require "stringio"

check("StringIO#read encodings", ["UTF-8", "ASCII-8BIT", "ASCII-8BIT"]) { io = StringIO.new("あ"); a = io.read.encoding.to_s; io.rewind; b = io.read(3).encoding.to_s; io.rewind; [a, b, io.read(0).encoding.to_s] }
check("StringIO#read keeps the string of the stream", ["あ", "UTF-8"]) { io = StringIO.new("あ"); io.read(3); [io.string, io.string.encoding.to_s] }
check("StringIO#read at eof", ["", nil]) { io = StringIO.new("a"); io.read; [io.read, io.read(1)] }
check("StringIO#read with outbuf", ["ab", "ab", true]) { io = StringIO.new("abcdef"); b = +"zzz"; r = io.read(2, b); [r.dup, b.dup, r.equal?(b)] }
check("StringIO#read outbuf without length", ["cdef", "cdef"]) { io = StringIO.new("abcdef"); b = +"zzz"; io.read(2); [io.read(nil, b).dup, b.dup] }

check("StringIO#set_encoding", %w[ASCII-8BIT ASCII-8BIT ASCII-8BIT UTF-8]) { io = StringIO.new("a").set_encoding(Encoding::BINARY); [io.external_encoding, io.read.encoding, StringIO.new("a".b).external_encoding, StringIO.new("a").external_encoding].map(&:name) }

check("StringIO.new with keywords", ["a", "a", "a", "a", true, "UTF-8"]) { [{ binmode: true }, { mode: "r" }, { textmode: true }, { flags: File::RDONLY }].map { StringIO.new(+"a", **it).read } + [StringIO.new(+"a", "r", binmode: true).external_encoding == Encoding::BINARY, StringIO.new(+"a", external_encoding: "UTF-8").read.encoding.to_s] }
check("StringIO.open with a keyword and a block", "a") { StringIO.open(+"a", binmode: true) { it.read } }
check_raises("StringIO.new with textmode and binmode", ArgumentError, "both textmode and binmode specified") { StringIO.new(+"a", textmode: true, binmode: true) }

check_finish
