require_relative "case"
require "open3"
require "rbconfig"

HARNESS = <<~C
  #define _GNU_SOURCE
  #include <errno.h>
  #include <malloc.h>
  #include <signal.h>
  #include <stdint.h>
  #include <stdio.h>
  #include <stdlib.h>
  #include <string.h>
  #include <sys/mman.h>
  #include <ruby.h>
  typedef unsigned long word;
  static word *list, *model;
  static long list_count, model_count, clen, sent;
  static int (*asked)(void *);
  static VALUE in(word v) { return v ^ 1; }
  static word outward(VALUE v) { return v ^ 1; }
  static VALUE list_in(word object, long place, word *given) { return in(*given); }
  static void side_list(word v, const word **words, long *count) { *words = list; *count = list_count; }
  static void side_list_length(word v, long count) { for (; list_count < count; list_count++) list[list_count] = 0; list_count = count; }
  static void side_list_put(word v, long place, const word *words, long count) { if (place + count > list_count) (void)(puts("put past the end"), exit(3)); memcpy(list + place, words, count * sizeof(word)); sent += count; }
  static void *side_allocate(size_t size) { return malloc(size); }
  static void *side_reallocate(void *place, size_t size) { return realloc(place, size); }
  static void side_release(void *place) { free(place); }
  static void faulted(int number, siginfo_t *told, void *rest) { if (!asked(told->si_addr)) { puts("a fault of another"); _exit(4); } }
  static void side_faulted(int (*ask)(void *)) { struct sigaction action = {0}; asked = ask; action.sa_sigaction = faulted; action.sa_flags = SA_SIGINFO | SA_NODEFER; sigaction(SIGSEGV, &action, NULL); }
  #include "PAGES"
  #define ROOM 40000
  static unsigned long long state = SEED;
  static long pick(long most) { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return most ? (long)(state % most) : 0; }
  static long near_or_far(long count) { static long last; if (pick(4)) last = (last + pick(40)) % count; else last = pick(count); return last; }
  static struct sheet *sheet;
  static void enter(void) { if (sheet->dirty && sheet_waits(sheet)) sheet_send(sheet, clen); sheet_shut(sheet, list_count); clen = list_count; }
  static void leave(int seen) {
    struct sheet *one;
    if (seen) sheet_send(sheet, clen), sheet->fresh = 1;
    for (one = sheets; one; one = one->next) if (one->dirty && !one->fresh) sheet_rest(one); else one->fresh = 0;
  }
  static void same(const char *where, long turn) {
    long i;
    if (list_count != model_count) { printf("%s, turn %ld: %ld values for %ld\\n", where, turn, list_count, model_count); exit(1); }
    for (i = 0; i < model_count; i++) if (list[i] != model[i]) { printf("%s, turn %ld: %ld at %ld for %ld\\n", where, turn, (long)list[i], i, (long)model[i]); exit(1); }
  }
  void Init_NAME(void) {
    long turn, n, i, away = 1;
    VALUE *place = pages(ROOM * sizeof(VALUE));
    list = calloc(ROOM, sizeof(word));
    model = calloc(ROOM, sizeof(word));
    for (i = 0; i < 20000; i++) list[i] = model[i] = pick(3) + 2;
    list_count = model_count = clen = 20000;
    sheet = sheet_guards(place, 1, list_count, 0);
    for (turn = 0; turn < 60000; turn++) {
      if (pick(3)) for (away = 1, n = pick(3); n > 0; n--) {
        i = near_or_far(list_count);
        switch (pick(8)) {
          case 0: if (list_count < ROOM / 2 + 4000) list[list_count++] = model[model_count++] = pick(3) + 2; break;
          case 1: if (list_count > 9000) list_count--, model_count--; break;
          default: list[i] = model[i] = pick(3) + 2;
        }
      }
      if (!pick(5)) {
        for (n = pick(4); n > 0; n--) (void)*(volatile VALUE *)(place + pick(clen));
        leave(0);
        same("what C only looks at stays", turn);
        continue;
      }
      if (away) enter();
      away = 0;
      for (n = pick(pick(20) ? 6 : 60); n > 0; n--) {
        i = near_or_far(clen);
        switch (pick(8)) {
          case 0: if (clen < ROOM / 2 + 4000) place[clen++] = in(model[model_count++] = pick(3) + 2); break;
          case 1: if (clen > 9000) clen--, model_count--; break;
          case 2: case 3: place[i] = in(model[i] = pick(3) + 2); break;
          default: if (place[i] != in(model[i])) { printf("C sees %ld at %ld for %ld, turn %ld\\n", (long)outward(place[i]), i, (long)model[i], turn); exit(1); }
        }
      }
      leave(1);
      same("what C has written is there", turn);
    }
    puts("same");
    exit(0);
  }
C

Case.plain("a large list is the same for both sides, whoever changes it and in whatever turn") do |name|
  Dir.mktmpdir do |room|
    source = File.join(room, "#{name}.c")
    (1..4).map { |seed| seed * 7_919_317 }.map do |seed|
      File.write(source, HARNESS.sub("PAGES") { File.expand_path("../../fixed/pages.h", __dir__) }.sub("SEED", seed.to_s).sub("NAME", name))
      text, status = Open3.capture2e("gcc", "-w", "-O1", "-shared", "-fPIC", *%w[rubyhdrdir rubyarchhdrdir].flat_map { |place| ["-I", RbConfig::CONFIG.fetch(place)] }, source, "-o", File.join(room, "#{name}.so"))
      text, status = Open3.capture2e(RbConfig.ruby, "-r", File.join(room, name), "-e", "") if status.success?
      Case.expect([seed, "same\n", 0], [seed, text, status.exitstatus || status.termsig])
    end.all?
  end
end
