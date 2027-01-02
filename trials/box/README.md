# C拡張を箱で包む試作 (2027-01-02、生成器には入れていない)

無改造のPicoRubyから、別のprocessにいる無改造のCRubyへC拡張を1つ読み込ませ、値はcopy、ほかのobjectは番号で渡す。登録されたclassとmethodは、読み込む前と後の差から拾う。`$S`は作業directory。

- bigdecimal 4.1.4: 3,368行のうち3,335行がCRubyと同じ。残りは`Range#bsearch`がPicoRubyに無い20行と、NoMethodErrorの文の違い13行。
- msgpack 1.8.8: 80行すべて同じ。
- 遅い: 小さい往復5,000回で2.75秒 (CRubyは0.006秒)、足し算20,000回で1.9秒 (0.004秒)。
- spinelのC拡張の仕組みは、21個のうち4個 (bcrypt_pbkdf、ed25519、racc、websocket_mask) だけが変更なしで通る。

`wire.rb`は両側で同じ通信、`world.rb`はCRubyの側、`box.rb`と`hook.rb`はPicoRubyの側。ほかは測定。
