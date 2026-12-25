#include <math.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include <mruby.h>
#include <mruby/array.h>
#include <mruby/class.h>
#include <mruby/data.h>
#include <mruby/error.h>
#include <mruby/hash.h>
#include <mruby/internal.h>
#include <mruby/numeric.h>
#include <mruby/presym.h>
#include <mruby/string.h>
#include <mruby/variable.h>
#include "../../picoruby-core-gaps/include/core_gaps.h"

#define NANOSECONDS 1000000000
#define DAY 86400
#define ZONE mrb_intern_lit(mrb, "__zone")

typedef __int128 wide;

enum mode { LOCAL, UTC, FIXED };

struct moment {
  int64_t seconds;
  int64_t numerator;
  int64_t denominator;
  int64_t year;
  int32_t nanoseconds;
  int32_t offset;
  int16_t yday;
  int8_t mode, month, day, hour, minute, second, wday, dst;
  bool ready;
  char zone[16];
};

static const struct mrb_data_type moment_type = {"Time", mrb_free};
static struct RClass *time_class;

static const char *const month_names[] = {"January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"};
static const char *const day_names[] = {"Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"};

static int64_t
floor_div(int64_t a, int64_t b)
{
  int64_t quotient = a / b;
  return a % b < 0 ? quotient - 1 : quotient;
}

static int64_t
days_from_civil(int64_t year, int64_t month, int64_t day)
{
  year -= month <= 2;
  int64_t era = floor_div(year, 400);
  int64_t of_era = year - era * 400;
  int64_t of_year = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1;
  return era * 146097 + of_era * 365 + of_era / 4 - of_era / 100 + of_year - 719468;
}

static bool
leap_year(int64_t year)
{
  return (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
}

static void
split_civil(struct moment *time, int64_t wall)
{
  int64_t days = floor_div(wall, DAY), rest = wall - days * DAY;
  time->hour = rest / 3600;
  time->minute = rest / 60 % 60;
  time->second = rest % 60;
  time->wday = ((days + 4) % 7 + 7) % 7;
  int64_t shifted = days + 719468;
  int64_t era = floor_div(shifted, 146097);
  int64_t of_era = shifted - era * 146097;
  int64_t year_of_era = (of_era - of_era / 1460 + of_era / 36524 - of_era / 146096) / 365;
  int64_t of_year = of_era - (365 * year_of_era + year_of_era / 4 - year_of_era / 100);
  int64_t part = (5 * of_year + 2) / 153;
  time->day = of_year - (153 * part + 2) / 5 + 1;
  time->month = part + (part < 10 ? 3 : -9);
  time->year = year_of_era + era * 400 + (time->month <= 2);
  time->yday = days - days_from_civil(time->year, 1, 1) + 1;
}

static bool
local_offset(int64_t seconds, int32_t *offset, int8_t *dst, char *zone)
{
  struct tm parts;
  time_t at = (time_t)seconds;
  tzset();
  if (!localtime_r(&at, &parts)) return false;
  *offset = (int32_t)parts.tm_gmtoff;
  if (dst) *dst = parts.tm_isdst > 0;
  if (zone) snprintf(zone, 16, "%s", parts.tm_zone ? parts.tm_zone : "");
  return true;
}

static struct moment *
moment_of(mrb_state *mrb, mrb_value object)
{
  struct moment *time = mrb_data_check_get_ptr(mrb, object, &moment_type);
  if (!time) mrb_raise(mrb, E_TYPE_ERROR, "uninitialized Time");
  return time;
}

static struct moment *
fields_of(mrb_state *mrb, mrb_value object)
{
  struct moment *time = moment_of(mrb, object);
  if (time->ready) return time;
  if (time->mode == UTC) time->offset = 0;
  if (time->mode != LOCAL) time->dst = 0;
  else if (!local_offset(time->seconds, &time->offset, &time->dst, time->zone)) mrb_raise(mrb, E_ARGUMENT_ERROR, "localtime error");
  split_civil(time, time->seconds + time->offset);
  time->ready = true;
  return time;
}

static mrb_value
allocate(mrb_state *mrb, struct RClass *klass, struct moment **made)
{
  mrb_value object = mrb_obj_value(mrb_data_object_alloc(mrb, klass, NULL, &moment_type));
  *made = mrb_calloc(mrb, 1, sizeof(struct moment));
  DATA_PTR(object) = *made;
  (*made)->denominator = 1;
  return object;
}

static wide
greatest_divisor(wide a, wide b)
{
  while (b) {
    wide rest = a % b;
    a = b;
    b = rest;
  }
  return a;
}

static void
set_rest(struct moment *time, wide numerator, wide denominator)
{
  if (numerator) {
    wide divisor = greatest_divisor(numerator, denominator);
    numerator /= divisor;
    denominator /= divisor;
  }
  if (numerator == 0 || denominator > INT64_MAX) {
    numerator = 0;
    denominator = 1;
  }
  time->numerator = (int64_t)numerator;
  time->denominator = (int64_t)denominator;
}

static void
range_check(mrb_state *mrb, wide seconds)
{
  if (seconds > (wide)1 << 60 || seconds < -((wide)1 << 60)) mrb_raise(mrb, E_RANGE_ERROR, "bignum too big to convert into 'long'");
}

static void
add_fraction(mrb_state *mrb, struct moment *time, wide numerator, wide denominator)
{
  wide whole = numerator / denominator, rest = numerator % denominator;
  if (rest < 0) {
    rest += denominator;
    whole--;
  }
  wide product = rest * NANOSECONDS;
  wide nanoseconds = product / denominator + time->nanoseconds, below = product % denominator;
  if (below) {
    if (denominator > INT64_MAX) below = 0;
    else {
      wide divisor = greatest_divisor(denominator, time->denominator);
      wide first = below * (time->denominator / divisor), second = (wide)time->numerator * (denominator / divisor);
      wide common = denominator / divisor * time->denominator;
      wide sum = first + second;
      if (sum >= common) {
        sum -= common;
        nanoseconds++;
      }
      set_rest(time, sum, common);
    }
  }
  whole += time->seconds;
  if (nanoseconds >= NANOSECONDS) {
    nanoseconds -= NANOSECONDS;
    whole++;
  }
  range_check(mrb, whole);
  time->seconds = (int64_t)whole;
  time->nanoseconds = (int32_t)nanoseconds;
  time->ready = false;
}

static void
add_float(mrb_state *mrb, struct moment *time, double value)
{
  if (isnan(value) || isinf(value)) mrb_raise(mrb, mrb_class_get(mrb, "FloatDomainError"), isnan(value) ? "NaN" : value < 0 ? "-Infinity" : "Infinity");
  double whole = trunc(value);
  if (fabs(whole) > 1e18) mrb_raise(mrb, E_RANGE_ERROR, "float out of range of Time");
  int exponent;
  double mantissa = frexp(value - whole, &exponent);
  wide numerator = (wide)ldexp(mantissa, 53);
  int bits = 53 - exponent;
  while (bits > 0 && numerator && !(numerator & 1)) {
    numerator >>= 1;
    bits--;
  }
  while (bits > 62) {
    numerator >>= 1;
    bits--;
  }
  add_fraction(mrb, time, (wide)(int64_t)whole * ((wide)1 << (numerator ? bits : 0)) + numerator, (wide)1 << (numerator ? bits : 0));
}

static bool
add_number(mrb_state *mrb, struct moment *time, mrb_value number, int sign)
{
  switch (mrb_type(number)) {
    case MRB_TT_INTEGER:
      add_fraction(mrb, time, (wide)mrb_integer(number) * sign, 1);
      return true;
    case MRB_TT_FLOAT:
      add_float(mrb, time, mrb_float(number) * sign);
      return true;
    case MRB_TT_RATIONAL: {
      mrb_value numerator = mrb_funcall_argv(mrb, number, MRB_SYM(numerator), 0, NULL), denominator = mrb_funcall_argv(mrb, number, MRB_SYM(denominator), 0, NULL);
      if (mrb_integer_p(numerator) && mrb_integer_p(denominator)) {
        add_fraction(mrb, time, (wide)mrb_integer(numerator) * sign, mrb_integer(denominator));
        return true;
      }
      mrb_value scale = mrb_int_value(mrb, NANOSECONDS);
      mrb_value nanoseconds = mrb_funcall_argv(mrb, mrb_funcall_argv(mrb, number, MRB_OPSYM(mul), 1, &scale), MRB_SYM(floor), 0, NULL);
      if (!mrb_integer_p(nanoseconds)) mrb_raise(mrb, E_RANGE_ERROR, "bignum too big to convert into 'long'");
      add_fraction(mrb, time, (wide)mrb_integer(nanoseconds) * sign, NANOSECONDS);
      return true;
    }
    default:
      return false;
  }
}

static void
add_exact(mrb_state *mrb, struct moment *time, mrb_value number, int sign)
{
  if (add_number(mrb, time, number, sign)) return;
  number = mrb_funcall_argv(mrb, mrb_obj_value(time_class), mrb_intern_lit(mrb, "__exact"), 1, &number);
  if (!add_number(mrb, time, number, sign)) mrb_raise(mrb, E_RANGE_ERROR, "bignum too big to convert into 'long'");
}

static double
exact_ratio(wide seconds, int64_t nanoseconds, int64_t numerator, int64_t denominator, int64_t divisor)
{
  wide total = seconds * NANOSECONDS + nanoseconds;
  bool negative = total < 0;
  if (negative) {
    total = -total;
    if (numerator) {
      total--;
      numerator = denominator - numerator;
    }
  }
  int length = 0;
  for (wide rest = total; rest; rest >>= 1) length++;
  int shift = 120 - length;
  if (shift > 60) shift = 60;
  if (shift < 0) shift = 0;
  wide scaled = (total << shift) + ((wide)numerator << shift) / denominator;
  wide quotient = scaled / divisor;
  if (scaled % divisor || numerator) quotient |= 1;
  int extra = 0;
  for (wide rest = quotient >> 62; rest; rest >>= 1) extra++;
  uint64_t top = (uint64_t)(quotient >> extra);
  if (extra && (quotient & (((wide)1 << extra) - 1))) top |= 1;
  double value = ldexp((double)top, extra - shift);
  return negative ? -value : value;
}

static mrb_value
time_s_allocate_now(mrb_state *mrb, struct RClass *klass)
{
  struct moment *time;
  mrb_value object = allocate(mrb, klass, &time);
  struct timespec now;
  clock_gettime(CLOCK_REALTIME, &now);
  time->seconds = now.tv_sec;
  time->nanoseconds = (int32_t)now.tv_nsec;
  return object;
}

static mrb_value
time_s_wall_now(mrb_state *mrb, mrb_value self)
{
  return time_s_allocate_now(mrb, mrb_class_ptr(self));
}

static mrb_value
split_arguments(mrb_state *mrb, mrb_value *options)
{
  const mrb_value *arguments;
  mrb_int count;
  mrb_value block;
  const mrb_kwargs keywords = {0, 0, NULL, NULL, options};
  mrb_get_args(mrb, "*:&", &arguments, &count, &keywords, &block);
  mrb_value list = mrb_ary_new_from_values(mrb, count, arguments);
  if (!mrb->c->ci->kw && count > 0 && mrb_hash_p(arguments[count - 1]) && mrb_hash_ptr(arguments[count - 1])->flags & HASH_IS_KEYWORDS) *options = mrb_hash_dup(mrb, mrb_ary_pop(mrb, list));
  return list;
}

static mrb_value
time_s_now(mrb_state *mrb, mrb_value self)
{
  if (!mrb->c->ci->kw && mrb_get_argc(mrb) == 0) {
    return mrb_class_ptr(self) == time_class ? time_s_allocate_now(mrb, time_class) : mrb_funcall_argv(mrb, self, MRB_SYM(new), 0, NULL);
  }
  mrb_value options;
  if (RARRAY_LEN(split_arguments(mrb, &options)) > 0) mrb_raise(mrb, E_ARGUMENT_ERROR, "wrong number of arguments (given 1, expected 0)");
  return mrb_funcall_argv(mrb, self, mrb_intern_lit(mrb, "__now"), 1, &options);
}

static mrb_value
time_s_at(mrb_state *mrb, mrb_value self)
{
  mrb_value number = mrb_nil_value();
  if (!mrb->c->ci->kw && mrb_get_argc(mrb) == 1) number = mrb_get_argv(mrb)[0];
  if (mrb_integer_p(number) || mrb_float_p(number) || mrb_type(number) == MRB_TT_RATIONAL) {
    struct moment *time;
    mrb_value object = allocate(mrb, mrb_class_ptr(self), &time);
    add_exact(mrb, time, number, 1);
    return object;
  }
  mrb_value options, arguments = split_arguments(mrb, &options);
  mrb_value parts[] = {arguments, options};
  return mrb_funcall_argv(mrb, self, mrb_intern_lit(mrb, "__at"), 2, parts);
}

static bool
small_integers(const mrb_value *arguments, mrb_int count, int64_t *values)
{
  static const int64_t least[] = {-1000000, 1, 1, 0, 0, 0, 0}, most[] = {1000000, 12, 31, 23, 59, 59, 999999};
  static const int64_t missing[] = {0, 1, 1, 0, 0, 0, 0};
  if (count < 1 || count > 7) return false;
  for (int i = 0; i < 7; i++) {
    if (i >= count) {
      values[i] = missing[i];
      continue;
    }
    if (!mrb_integer_p(arguments[i])) return false;
    values[i] = mrb_integer(arguments[i]);
    if (values[i] < least[i] || values[i] > most[i]) return false;
  }
  return true;
}

static int64_t
wall_seconds(const int64_t *values)
{
  return days_from_civil(values[0], values[1], values[2]) * DAY + values[3] * 3600 + values[4] * 60 + values[5];
}

static int64_t
from_wall(int64_t wall, int dst)
{
  int32_t before = 0, after = 0, at_first, at_second;
  int8_t first_dst = 0, second_dst = 0;
  local_offset(wall - DAY, &before, NULL, NULL);
  local_offset(wall + DAY, &after, NULL, NULL);
  int64_t first = wall - before, second = wall - after;
  if (!local_offset(first, &at_first, &first_dst, NULL) || !local_offset(second, &at_second, &second_dst, NULL)) return first;
  bool first_valid = at_first == before, second_valid = at_second == after;
  if (first_valid && second_valid) return first == second ? first : dst >= 0 ? (first_dst == dst ? first : second) : second;
  if (first_valid || second_valid) return first_valid ? first : second;
  return first;
}

static mrb_value
from_parts(mrb_state *mrb, mrb_value self, bool utc)
{
  int64_t values[7];
  if (mrb->c->ci->kw || !small_integers(mrb_get_argv(mrb), mrb_get_argc(mrb), values)) {
    const mrb_value *arguments;
    mrb_int count;
    mrb_get_args(mrb, "*", &arguments, &count);
    mrb_value parts[] = {mrb_bool_value(utc), mrb_ary_new_from_values(mrb, count, arguments)};
    return mrb_funcall_argv(mrb, self, mrb_intern_lit(mrb, "__from_parts"), 2, parts);
  }
  struct moment *time;
  mrb_value object = allocate(mrb, mrb_class_ptr(self), &time);
  time->mode = utc ? UTC : LOCAL;
  time->seconds = utc ? wall_seconds(values) : from_wall(wall_seconds(values), -1);
  time->nanoseconds = (int32_t)values[6] * 1000;
  return object;
}

static mrb_value
time_s_utc(mrb_state *mrb, mrb_value self)
{
  return from_parts(mrb, self, true);
}

static mrb_value
time_s_local(mrb_state *mrb, mrb_value self)
{
  return from_parts(mrb, self, false);
}

static mrb_value
time_s_wall_to_seconds(mrb_state *mrb, mrb_value self)
{
  mrb_int values[6], dst = -1;
  mrb_bool local;
  mrb_get_args(mrb, "iiiiiib|i", &values[0], &values[1], &values[2], &values[3], &values[4], &values[5], &local, &dst);
  int64_t wall = wall_seconds((int64_t[]){values[0], values[1], values[2], values[3], values[4], values[5]});
  return mrb_int_value(mrb, local ? from_wall(wall, (int)dst) : wall);
}

static mrb_value
time_set(mrb_state *mrb, mrb_value self)
{
  mrb_value seconds, below, offset;
  mrb_get_args(mrb, "ooo", &seconds, &below, &offset);
  mrb_check_frozen_value(mrb, self);
  struct moment *time = mrb_data_check_get_ptr(mrb, self, &moment_type);
  if (!time) {
    time = mrb_calloc(mrb, 1, sizeof(struct moment));
    mrb_data_init(self, time, &moment_type);
  }
  memset(time, 0, sizeof(struct moment));
  time->denominator = 1;
  add_exact(mrb, time, seconds, 1);
  add_exact(mrb, time, below, 1);
  time->mode = mrb_nil_p(offset) ? LOCAL : mrb_true_p(offset) ? UTC : FIXED;
  if (mrb_integer_p(offset)) time->offset = (int32_t)mrb_integer(offset);
  return self;
}

static mrb_value
time_set_offset(mrb_state *mrb, mrb_value self)
{
  mrb_value offset;
  mrb_get_args(mrb, "o", &offset);
  mrb_check_frozen_value(mrb, self);
  struct moment *time = moment_of(mrb, self);
  time->mode = mrb_nil_p(offset) ? LOCAL : mrb_true_p(offset) ? UTC : FIXED;
  if (mrb_integer_p(offset)) time->offset = (int32_t)mrb_integer(offset);
  time->ready = false;
  if (!mrb_nil_p(mrb_iv_get(mrb, self, ZONE))) mrb_iv_remove(mrb, self, ZONE);
  return self;
}

static mrb_value
time_keep_zone(mrb_state *mrb, mrb_value self)
{
  mrb_iv_set(mrb, self, ZONE, mrb_get_arg1(mrb));
  return self;
}

static mrb_value
time_initialize(mrb_state *mrb, mrb_value self)
{
  if (mrb_get_argc(mrb) == 0 && !mrb->c->ci->kw) {
    struct moment *time = mrb_calloc(mrb, 1, sizeof(struct moment));
    mrb_data_init(self, time, &moment_type);
    struct timespec now;
    clock_gettime(CLOCK_REALTIME, &now);
    time->seconds = now.tv_sec;
    time->nanoseconds = (int32_t)now.tv_nsec;
    time->denominator = 1;
    return self;
  }
  mrb_value options, arguments = split_arguments(mrb, &options);
  mrb_value parts[] = {arguments, options};
  mrb_funcall_argv(mrb, self, mrb_intern_lit(mrb, "__build"), 2, parts);
  return self;
}

static mrb_value
time_initialize_copy(mrb_state *mrb, mrb_value self)
{
  mrb_value other = mrb_get_arg1(mrb);
  if (mrb_obj_equal(mrb, self, other)) return self;
  struct moment *from = moment_of(mrb, other), *to = mrb_data_check_get_ptr(mrb, self, &moment_type);
  if (!to) {
    to = mrb_malloc(mrb, sizeof(struct moment));
    mrb_data_init(self, to, &moment_type);
  }
  *to = *from;
  return self;
}

static mrb_value
copy_as(mrb_state *mrb, mrb_value self, struct RClass *klass, struct moment **made)
{
  struct moment *from = moment_of(mrb, self);
  mrb_value copy = allocate(mrb, klass, made);
  **made = *from;
  mrb_value zone = mrb_iv_get(mrb, self, ZONE);
  if (!mrb_nil_p(zone)) mrb_iv_set(mrb, copy, ZONE, zone);
  return copy;
}

static mrb_value
moved(mrb_state *mrb, mrb_value self, mrb_value number, int sign)
{
  struct moment *time;
  mrb_value result = copy_as(mrb, self, time_class, &time);
  add_exact(mrb, time, number, sign);
  if (!mrb_nil_p(mrb_iv_get(mrb, result, ZONE))) mrb_funcall_argv(mrb, result, mrb_intern_lit(mrb, "__follow_zone"), 0, NULL);
  return result;
}

static mrb_value
time_add(mrb_state *mrb, mrb_value self)
{
  mrb_value number = mrb_get_arg1(mrb);
  if (mrb_obj_is_kind_of(mrb, number, time_class) && mrb_data_p(number)) mrb_raise(mrb, E_TYPE_ERROR, "time + time?");
  return moved(mrb, self, number, 1);
}

static mrb_value
time_subtract(mrb_state *mrb, mrb_value self)
{
  mrb_value object = mrb_get_arg1(mrb);
  struct moment *other = mrb_data_check_get_ptr(mrb, object, &moment_type);
  if (!other) return moved(mrb, self, object, -1);
  struct moment *time = moment_of(mrb, self);
  wide divisor = greatest_divisor(time->denominator, other->denominator);
  wide common = time->denominator / divisor * other->denominator;
  wide rest = time->numerator * (common / time->denominator) - other->numerator * (common / other->denominator);
  wide seconds = (wide)time->seconds - other->seconds;
  int64_t nanoseconds = (int64_t)time->nanoseconds - other->nanoseconds;
  if (rest < 0) {
    rest += common;
    nanoseconds--;
  }
  while (common > INT64_MAX) {
    common >>= 1;
    rest >>= 1;
  }
  return mrb_float_value(mrb, exact_ratio(seconds, nanoseconds, (int64_t)rest, (int64_t)common, 1) / NANOSECONDS);
}

static int
compare(const struct moment *a, const struct moment *b)
{
  if (a->seconds != b->seconds) return a->seconds < b->seconds ? -1 : 1;
  if (a->nanoseconds != b->nanoseconds) return a->nanoseconds < b->nanoseconds ? -1 : 1;
  wide first = (wide)a->numerator * b->denominator, second = (wide)b->numerator * a->denominator;
  return first == second ? 0 : first < second ? -1 : 1;
}

static mrb_value
time_compare(mrb_state *mrb, mrb_value self)
{
  mrb_value object = mrb_get_arg1(mrb);
  struct moment *other = mrb_data_check_get_ptr(mrb, object, &moment_type);
  if (other) return mrb_int_value(mrb, compare(moment_of(mrb, self), other));
  if (mrb_immediate_p(object) || mrb_float_p(object) || mrb_string_p(object)) return mrb_nil_value();
  return mrb_funcall_argv(mrb, self, mrb_intern_lit(mrb, "__compare_by"), 1, &object);
}

static mrb_value
time_eql(mrb_state *mrb, mrb_value self)
{
  struct moment *other = mrb_data_check_get_ptr(mrb, mrb_get_arg1(mrb), &moment_type);
  return mrb_bool_value(other && compare(moment_of(mrb, self), other) == 0);
}

static mrb_value
time_hash(mrb_state *mrb, mrb_value self)
{
  struct moment *time = moment_of(mrb, self);
  uint64_t hash = (uint64_t)time->seconds * 0x9e3779b97f4a7c15u;
  hash = (hash ^ (uint64_t)time->nanoseconds) * 0xff51afd7ed558ccdu;
  hash = (hash ^ (uint64_t)time->numerator) * 0xc4ceb9fe1a85ec53u;
  return mrb_int_value(mrb, (mrb_int)((hash ^ hash >> 32) >> 3));
}

static mrb_value
time_to_i(mrb_state *mrb, mrb_value self)
{
  return mrb_int_value(mrb, moment_of(mrb, self)->seconds);
}

static mrb_value
time_to_f(mrb_state *mrb, mrb_value self)
{
  struct moment *time = moment_of(mrb, self);
  return mrb_float_value(mrb, exact_ratio(time->seconds, time->nanoseconds, time->numerator, time->denominator, 1) / NANOSECONDS);
}

static mrb_value
time_nsec(mrb_state *mrb, mrb_value self)
{
  return mrb_int_value(mrb, moment_of(mrb, self)->nanoseconds);
}

static mrb_value
time_usec(mrb_state *mrb, mrb_value self)
{
  return mrb_int_value(mrb, moment_of(mrb, self)->nanoseconds / 1000);
}

static mrb_value
time_rest(mrb_state *mrb, mrb_value self)
{
  struct moment *time = moment_of(mrb, self);
  if (time->numerator == 0) return mrb_nil_value();
  mrb_value parts[] = {mrb_int_value(mrb, time->numerator), mrb_int_value(mrb, time->denominator)};
  return mrb_ary_new_from_values(mrb, 2, parts);
}

#define FIELD(name, field) \
  static mrb_value \
  time_##name(mrb_state *mrb, mrb_value self) \
  { \
    return mrb_int_value(mrb, fields_of(mrb, self)->field); \
  }
FIELD(year, year)
FIELD(month, month)
FIELD(day, day)
FIELD(hour, hour)
FIELD(minute, minute)
FIELD(second, second)
FIELD(wday, wday)
FIELD(yday, yday)
FIELD(utc_offset, offset)

static mrb_value
time_dst(mrb_state *mrb, mrb_value self)
{
  mrb_value zone = mrb_iv_get(mrb, self, ZONE);
  if (!mrb_nil_p(zone) && mrb_respond_to(mrb, zone, mrb_intern_lit(mrb, "dst?"))) return mrb_bool_value(mrb_test(mrb_funcall_argv(mrb, zone, mrb_intern_lit(mrb, "dst?"), 1, &self)));
  return mrb_bool_value(fields_of(mrb, self)->dst);
}

static mrb_value
time_utc_p(mrb_state *mrb, mrb_value self)
{
  return mrb_bool_value(moment_of(mrb, self)->mode == UTC);
}

static mrb_value
time_zone(mrb_state *mrb, mrb_value self)
{
  mrb_value zone = mrb_iv_get(mrb, self, ZONE);
  if (!mrb_nil_p(zone)) return zone;
  struct moment *time = fields_of(mrb, self);
  if (time->mode == UTC) return mrb_str_new_lit(mrb, "UTC");
  return time->mode == FIXED ? mrb_nil_value() : mrb_str_new_cstr(mrb, time->zone);
}

static mrb_value
time_utc(mrb_state *mrb, mrb_value self)
{
  struct moment *time = moment_of(mrb, self);
  if (time->mode == UTC) return self;
  mrb_check_frozen_value(mrb, self);
  time->mode = UTC;
  time->ready = false;
  if (!mrb_nil_p(mrb_iv_get(mrb, self, ZONE))) mrb_iv_remove(mrb, self, ZONE);
  return self;
}

static mrb_value
time_getutc(mrb_state *mrb, mrb_value self)
{
  struct moment *time;
  mrb_value copy = copy_as(mrb, self, mrb_obj_class(mrb, self), &time);
  return time_utc(mrb, copy);
}

static mrb_value
time_localtime(mrb_state *mrb, mrb_value self)
{
  mrb_value zone = mrb_nil_value();
  mrb_get_args(mrb, "|o", &zone);
  if (!mrb_nil_p(zone)) return mrb_funcall_argv(mrb, self, mrb_intern_lit(mrb, "__move_to"), 1, &zone);
  struct moment *time = moment_of(mrb, self);
  if (time->mode == LOCAL) return self;
  mrb_check_frozen_value(mrb, self);
  time->mode = LOCAL;
  time->ready = false;
  if (!mrb_nil_p(mrb_iv_get(mrb, self, ZONE))) mrb_iv_remove(mrb, self, ZONE);
  return self;
}

static mrb_value
time_getlocal(mrb_state *mrb, mrb_value self)
{
  mrb_value zone = mrb_nil_value();
  mrb_get_args(mrb, "|o", &zone);
  struct moment *time;
  mrb_value copy = copy_as(mrb, self, mrb_obj_class(mrb, self), &time);
  if (!mrb_nil_p(zone)) return mrb_funcall_argv(mrb, copy, mrb_intern_lit(mrb, "__move_to"), 1, &zone);
  time->mode = LOCAL;
  time->ready = false;
  if (!mrb_nil_p(mrb_iv_get(mrb, copy, ZONE))) mrb_iv_remove(mrb, copy, ZONE);
  return copy;
}

static int
year_text(char *text, size_t size, int64_t year)
{
  return year < 0 ? snprintf(text, size, "-%04lld", (long long)-year) : snprintf(text, size, "%04lld", (long long)year);
}

static int
stamp(char *text, size_t size, struct moment *time, char between)
{
  int length = year_text(text, size, time->year);
  return length + snprintf(text + length, size - length, "-%02d-%02d%c%02d:%02d:%02d", time->month, time->day, between, time->hour, time->minute, time->second);
}

static int
offset_text(char *text, size_t size, struct moment *time, const char *colon)
{
  int offset = abs(time->offset);
  return snprintf(text, size, "%c%02d%s%02d", time->offset < 0 ? '-' : '+', offset / 3600, colon, offset / 60 % 60);
}

static mrb_value
time_to_s(mrb_state *mrb, mrb_value self)
{
  struct moment *time = fields_of(mrb, self);
  char text[80];
  int length = stamp(text, sizeof(text), time, ' ');
  text[length++] = ' ';
  if (time->mode == UTC) length += snprintf(text + length, sizeof(text) - length, "UTC");
  else length += offset_text(text + length, sizeof(text) - length, time, "");
  return mrb_str_new(mrb, text, length);
}

static mrb_value
time_iso8601(mrb_state *mrb, mrb_value self)
{
  mrb_int digits = 0;
  mrb_get_args(mrb, "|i", &digits);
  if (digits < 0) digits = 0;
  struct moment *time = fields_of(mrb, self);
  char text[80];
  mrb_value result = mrb_str_new(mrb, text, stamp(text, sizeof(text), time, 'T'));
  if (digits > 0) {
    snprintf(text, sizeof(text), ".%09d", (int)time->nanoseconds);
    mrb_str_cat(mrb, result, text, digits < 9 ? digits + 1 : 10);
    if (digits > 9) {
      wide rest = time->numerator;
      for (mrb_int i = 9; i < digits; i++) {
        rest *= 10;
        char digit = '0' + (char)(rest / time->denominator);
        rest %= time->denominator;
        mrb_str_cat(mrb, result, &digit, 1);
      }
    }
  }
  if (time->mode == UTC) mrb_str_cat_lit(mrb, result, "Z");
  else mrb_str_cat(mrb, result, text, offset_text(text, sizeof(text), time, ":"));
  return result;
}

struct directive {
  char pad;
  bool upper, swap;
  int colons;
  int width;
};

static void
put_text(mrb_state *mrb, mrb_value result, const char *text, int length, struct directive *directive)
{
  for (int i = length; i < directive->width; i++) mrb_str_cat(mrb, result, directive->pad == '0' ? "0" : " ", 1);
  for (int i = 0; i < length; i++) {
    char letter = text[i];
    if (letter >= 'a' && letter <= 'z' && (directive->upper || (directive->swap && !directive->upper))) letter -= 32;
    mrb_str_cat(mrb, result, &letter, 1);
  }
}

static void
put_number(mrb_state *mrb, mrb_value result, int64_t number, int width, char pad, struct directive *directive)
{
  char text[32];
  if (directive->pad) pad = directive->pad;
  if (directive->width > 0) width = directive->width;
  if (width > 1024) mrb_raise(mrb, mrb_class_get_under(mrb, mrb_module_get(mrb, "Errno"), "ERANGE"), "Numerical result out of range");
  int length = snprintf(text, sizeof(text), "%lld", (long long)(number < 0 ? -number : number));
  int missing = pad == '-' ? 0 : width - length - (number < 0);
  if (number < 0 && pad == '0') mrb_str_cat_lit(mrb, result, "-");
  for (int i = 0; i < missing; i++) mrb_str_cat(mrb, result, pad == '_' ? " " : "0", 1);
  if (number < 0 && pad != '0') mrb_str_cat_lit(mrb, result, "-");
  mrb_str_cat(mrb, result, text, length);
}

static bool
put_offset(mrb_state *mrb, mrb_value result, struct moment *time, struct directive *directive)
{
  int offset = abs(time->offset), hours = offset / 3600, minutes = offset / 60 % 60, seconds = offset % 60;
  char tail[16] = "", head[8];
  char sign = time->offset < 0 ? '-' : '+';
  switch (directive->colons) {
    case 0: snprintf(tail, sizeof(tail), "%02d", minutes); break;
    case 1: snprintf(tail, sizeof(tail), ":%02d", minutes); break;
    case 2: snprintf(tail, sizeof(tail), ":%02d:%02d", minutes, seconds); break;
    case 3:
      if (seconds) snprintf(tail, sizeof(tail), ":%02d:%02d", minutes, seconds);
      else if (minutes) snprintf(tail, sizeof(tail), ":%02d", minutes);
      break;
    default: return false;
  }
  int digits = snprintf(head, sizeof(head), directive->pad == '_' ? "%d" : "%02d", hours);
  int width = directive->width - (int)strlen(tail) - 1;
  int missing = width > digits ? width - digits : 0;
  if (directive->pad == '_') {
    if (missing == 0 && digits < 2) missing = 1;
    for (int i = 0; i < missing; i++) mrb_str_cat_lit(mrb, result, " ");
    mrb_str_cat(mrb, result, &sign, 1);
  }
  else {
    mrb_str_cat(mrb, result, &sign, 1);
    for (int i = 0; i < missing; i++) mrb_str_cat_lit(mrb, result, "0");
  }
  mrb_str_cat_cstr(mrb, result, head);
  mrb_str_cat_cstr(mrb, result, tail);
  return true;
}

static void
commercial(struct moment *time, int64_t *year, int *week)
{
  int day = time->wday ? time->wday : 7;
  int thursday = time->yday - day + 4;
  *year = time->year;
  if (thursday < 1) thursday += leap_year(--*year) ? 366 : 365;
  else if (thursday > (leap_year(*year) ? 366 : 365)) {
    thursday -= leap_year(*year) ? 366 : 365;
    ++*year;
  }
  *week = (thursday - 1) / 7 + 1;
}

static void format_into(mrb_state *mrb, mrb_value result, mrb_value self, const char *format, const char *end);

static void
put_composed(mrb_state *mrb, mrb_value result, mrb_value self, const char *format, struct directive *directive)
{
  mrb_value part = mrb_str_new_capa(mrb, 32);
  format_into(mrb, part, self, format, format + strlen(format));
  put_text(mrb, result, RSTRING_PTR(part), (int)RSTRING_LEN(part), directive);
}

static void
put_fraction(mrb_state *mrb, mrb_value result, struct moment *time, int digits)
{
  char text[16];
  snprintf(text, sizeof(text), "%09d", (int)time->nanoseconds);
  mrb_str_cat(mrb, result, text, digits < 9 ? digits : 9);
  wide rest = time->numerator;
  for (int i = 9; i < digits; i++) {
    rest *= 10;
    char digit = '0' + (char)(rest / time->denominator);
    rest %= time->denominator;
    mrb_str_cat(mrb, result, &digit, 1);
  }
}

static bool
put_directive(mrb_state *mrb, mrb_value result, mrb_value self, char letter, struct directive *directive)
{
  struct moment *time = fields_of(mrb, self);
  int64_t year;
  int week, hour = time->hour % 12 ? time->hour % 12 : 12;
  if (directive->colons && letter != 'z') return false;
  switch (letter) {
    case 'Y': put_number(mrb, result, time->year, time->year < 0 ? 5 : 4, '0', directive); break;
    case 'C': put_number(mrb, result, floor_div(time->year, 100), 2, '0', directive); break;
    case 'y': put_number(mrb, result, time->year - floor_div(time->year, 100) * 100, 2, '0', directive); break;
    case 'm': put_number(mrb, result, time->month, 2, '0', directive); break;
    case 'd': put_number(mrb, result, time->day, 2, '0', directive); break;
    case 'e': put_number(mrb, result, time->day, 2, '_', directive); break;
    case 'j': put_number(mrb, result, time->yday, 3, '0', directive); break;
    case 'H': put_number(mrb, result, time->hour, 2, '0', directive); break;
    case 'k': put_number(mrb, result, time->hour, 2, '_', directive); break;
    case 'I': put_number(mrb, result, hour, 2, '0', directive); break;
    case 'l': put_number(mrb, result, hour, 2, '_', directive); break;
    case 'M': put_number(mrb, result, time->minute, 2, '0', directive); break;
    case 'S': put_number(mrb, result, time->second, 2, '0', directive); break;
    case 's': put_number(mrb, result, time->seconds, 1, '0', directive); break;
    case 'u': put_number(mrb, result, time->wday ? time->wday : 7, 1, '0', directive); break;
    case 'w': put_number(mrb, result, time->wday, 1, '0', directive); break;
    case 'U': put_number(mrb, result, (time->yday + 6 - time->wday) / 7, 2, '0', directive); break;
    case 'W': put_number(mrb, result, (time->yday + 6 - (time->wday + 6) % 7) / 7, 2, '0', directive); break;
    case 'G': commercial(time, &year, &week); put_number(mrb, result, year, year < 0 ? 5 : 4, '0', directive); break;
    case 'g': commercial(time, &year, &week); put_number(mrb, result, year - floor_div(year, 100) * 100, 2, '0', directive); break;
    case 'V': commercial(time, &year, &week); put_number(mrb, result, week, 2, '0', directive); break;
    case 'L': put_fraction(mrb, result, time, directive->width > 0 ? directive->width : 3); break;
    case 'N': put_fraction(mrb, result, time, directive->width > 0 ? directive->width : 9); break;
    case 'A': put_text(mrb, result, day_names[time->wday], (int)strlen(day_names[time->wday]), directive); break;
    case 'a': put_text(mrb, result, day_names[time->wday], 3, directive); break;
    case 'B': put_text(mrb, result, month_names[time->month - 1], (int)strlen(month_names[time->month - 1]), directive); break;
    case 'b': case 'h': put_text(mrb, result, month_names[time->month - 1], 3, directive); break;
    case 'p': {
      bool lower = directive->swap && !directive->upper;
      struct directive plain = {.pad = directive->pad, .width = directive->width};
      put_text(mrb, result, time->hour < 12 ? (lower ? "am" : "AM") : (lower ? "pm" : "PM"), 2, &plain);
      break;
    }
    case 'P': put_text(mrb, result, time->hour < 12 ? "am" : "pm", 2, directive); break;
    case 'Z': {
      mrb_value zone = mrb_iv_get(mrb, self, ZONE);
      if (mrb_nil_p(zone)) zone = time_zone(mrb, self);
      else zone = mrb_respond_to(mrb, zone, mrb_intern_lit(mrb, "abbr")) ? mrb_funcall_argv(mrb, zone, mrb_intern_lit(mrb, "abbr"), 1, &self) : mrb_nil_value();
      zone = mrb_nil_p(zone) ? mrb_str_new_lit(mrb, "") : mrb_obj_as_string(mrb, zone);
      if (directive->swap && !directive->upper) {
        zone = mrb_str_dup(mrb, zone);
        for (mrb_int i = 0; i < RSTRING_LEN(zone); i++) if (RSTRING_PTR(zone)[i] >= 'A' && RSTRING_PTR(zone)[i] <= 'Z') RSTRING_PTR(zone)[i] += 32;
      }
      struct directive plain = {.pad = directive->pad, .width = directive->width, .upper = directive->upper};
      put_text(mrb, result, RSTRING_PTR(zone), (int)RSTRING_LEN(zone), &plain);
      break;
    }
    case 'z': return put_offset(mrb, result, time, directive);
    case 'n': put_text(mrb, result, "\n", 1, directive); break;
    case 't': put_text(mrb, result, "\t", 1, directive); break;
    case '%': put_text(mrb, result, "%", 1, directive); break;
    case 'c': put_composed(mrb, result, self, "%a %b %e %H:%M:%S %Y", directive); break;
    case 'D': case 'x': put_composed(mrb, result, self, "%m/%d/%y", directive); break;
    case 'F': put_composed(mrb, result, self, "%Y-%m-%d", directive); break;
    case 'T': case 'X': put_composed(mrb, result, self, "%H:%M:%S", directive); break;
    case 'R': put_composed(mrb, result, self, "%H:%M", directive); break;
    case 'r': put_composed(mrb, result, self, "%I:%M:%S %p", directive); break;
    case 'v': put_composed(mrb, result, self, "%e-%^b-%4Y", directive); break;
    default: return false;
  }
  return true;
}

static void
format_into(mrb_state *mrb, mrb_value result, mrb_value self, const char *format, const char *end)
{
  int arena = mrb_gc_arena_save(mrb);
  while (format < end) {
    const char *percent = memchr(format, '%', end - format);
    if (!percent) percent = end;
    mrb_str_cat(mrb, result, format, percent - format);
    if (percent == end) return;
    const char *at = percent + 1;
    struct directive directive = {0};
    for (; at < end; at++) {
      if (*at == '-' || *at == '_' || *at == '0') directive.pad = *at;
      else if (*at == '^') directive.upper = true;
      else if (*at == '#') directive.swap = true;
      else break;
    }
    while (at < end && *at >= '0' && *at <= '9' && directive.width < 100000) directive.width = directive.width * 10 + (*at++ - '0');
    while (at < end && *at == ':') {
      directive.colons++;
      at++;
    }
    if (at + 1 < end && (*at == 'E' || *at == 'O') && strchr(*at == 'E' ? "cCxXyY" : "deHkIlmMSuUVwWy", at[1])) at++;
    if (at < end && *at && put_directive(mrb, result, self, *at, &directive)) {
      format = at + 1;
    }
    else {
      format = at < end ? at + 1 : end;
      mrb_str_cat(mrb, result, percent, format - percent);
    }
    mrb_gc_arena_restore(mrb, arena);
  }
}

static mrb_value
time_strftime(mrb_state *mrb, mrb_value self)
{
  mrb_value format;
  mrb_get_args(mrb, "S", &format);
  format = mrb_str_dup_frozen(mrb, format);
  mrb_value result = mrb_str_new_capa(mrb, 32);
  format_into(mrb, result, self, RSTRING_PTR(format), RSTRING_END(format));
  if (RSTR_BINARY_P(mrb_str_ptr(format))) RSTR_ENCODING_SET(mrb_str_ptr(result), MRB_STR_ENCODING_BINARY);
  return result;
}

void
mrb_picoruby_time_native_gem_init(mrb_state *mrb)
{
  mrb_const_remove(mrb, mrb_obj_value(mrb->object_class), MRB_SYM(Time));
  struct RClass *time = time_class = mrb_define_class(mrb, "Time", mrb->object_class);
  MRB_SET_INSTANCE_TT(time, MRB_TT_DATA);
  mrb_include_module(mrb, time, mrb_module_get(mrb, "Comparable"));

  mrb_define_class_method(mrb, time, "__wall_now", time_s_wall_now, MRB_ARGS_NONE());
  mrb_define_class_method(mrb, time, "now", time_s_now, MRB_ARGS_ANY());
  mrb_define_class_method(mrb, time, "at", time_s_at, MRB_ARGS_ANY());
  mrb_define_class_method(mrb, time, "utc", time_s_utc, MRB_ARGS_ANY());
  mrb_define_class_method(mrb, time, "gm", time_s_utc, MRB_ARGS_ANY());
  mrb_define_class_method(mrb, time, "local", time_s_local, MRB_ARGS_ANY());
  mrb_define_class_method(mrb, time, "mktime", time_s_local, MRB_ARGS_ANY());
  mrb_define_class_method(mrb, time, "__wall_to_seconds", time_s_wall_to_seconds, MRB_ARGS_ARG(7, 1));

  mrb_define_private_method(mrb, time, "initialize", time_initialize, MRB_ARGS_ANY());
  mrb_define_private_method(mrb, time, "initialize_copy", time_initialize_copy, MRB_ARGS_REQ(1));
  mrb_define_private_method(mrb, time, "__set", time_set, MRB_ARGS_REQ(3));
  mrb_define_private_method(mrb, time, "__set_offset", time_set_offset, MRB_ARGS_REQ(1));
  mrb_define_private_method(mrb, time, "__keep_zone", time_keep_zone, MRB_ARGS_REQ(1));
  mrb_define_private_method(mrb, time, "__rest", time_rest, MRB_ARGS_NONE());

  static const struct {
    const char *name;
    mrb_func_t function;
    mrb_aspec arguments;
  } methods[] = {
    {"+", time_add, MRB_ARGS_REQ(1)}, {"-", time_subtract, MRB_ARGS_REQ(1)}, {"<=>", time_compare, MRB_ARGS_REQ(1)}, {"eql?", time_eql, MRB_ARGS_REQ(1)}, {"hash", time_hash, MRB_ARGS_NONE()},
    {"to_i", time_to_i, MRB_ARGS_NONE()}, {"tv_sec", time_to_i, MRB_ARGS_NONE()}, {"to_f", time_to_f, MRB_ARGS_NONE()},
    {"nsec", time_nsec, MRB_ARGS_NONE()}, {"tv_nsec", time_nsec, MRB_ARGS_NONE()}, {"usec", time_usec, MRB_ARGS_NONE()}, {"tv_usec", time_usec, MRB_ARGS_NONE()},
    {"year", time_year, MRB_ARGS_NONE()}, {"month", time_month, MRB_ARGS_NONE()}, {"mon", time_month, MRB_ARGS_NONE()}, {"day", time_day, MRB_ARGS_NONE()}, {"mday", time_day, MRB_ARGS_NONE()},
    {"hour", time_hour, MRB_ARGS_NONE()}, {"min", time_minute, MRB_ARGS_NONE()}, {"sec", time_second, MRB_ARGS_NONE()}, {"wday", time_wday, MRB_ARGS_NONE()}, {"yday", time_yday, MRB_ARGS_NONE()},
    {"utc_offset", time_utc_offset, MRB_ARGS_NONE()}, {"gmt_offset", time_utc_offset, MRB_ARGS_NONE()}, {"gmtoff", time_utc_offset, MRB_ARGS_NONE()},
    {"dst?", time_dst, MRB_ARGS_NONE()}, {"isdst", time_dst, MRB_ARGS_NONE()}, {"utc?", time_utc_p, MRB_ARGS_NONE()}, {"gmt?", time_utc_p, MRB_ARGS_NONE()}, {"zone", time_zone, MRB_ARGS_NONE()},
    {"utc", time_utc, MRB_ARGS_NONE()}, {"gmtime", time_utc, MRB_ARGS_NONE()}, {"getutc", time_getutc, MRB_ARGS_NONE()}, {"getgm", time_getutc, MRB_ARGS_NONE()},
    {"localtime", time_localtime, MRB_ARGS_OPT(1)}, {"getlocal", time_getlocal, MRB_ARGS_OPT(1)},
    {"to_s", time_to_s, MRB_ARGS_NONE()}, {"iso8601", time_iso8601, MRB_ARGS_OPT(1)}, {"xmlschema", time_iso8601, MRB_ARGS_OPT(1)}, {"strftime", time_strftime, MRB_ARGS_REQ(1)},
  };
  for (size_t i = 0; i < sizeof(methods) / sizeof(*methods); i++) mrb_define_method(mrb, time, methods[i].name, methods[i].function, methods[i].arguments);
}

void
mrb_picoruby_time_native_gem_final(mrb_state *mrb)
{
}
