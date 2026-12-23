#include <errno.h>
#include <string.h>
#include <sys/socket.h>

#include <mruby.h>
#include <mruby/class.h>
#include <mruby/data.h>
#include <mruby/error.h>
#include <mruby/presym.h>
#include <mruby/string.h>
#include <mruby/variable.h>

#include <mbedtls/ctr_drbg.h>
#include <mbedtls/entropy.h>
#include <mbedtls/error.h>
#include <mbedtls/ssl.h>
#include <mbedtls/x509_crt.h>

#ifndef MSG_NOSIGNAL
#define MSG_NOSIGNAL 0
#endif

typedef struct {
  int fd;
  int saved_errno;
  mrb_bool verify_hostname;
  mbedtls_ssl_context ssl;
  mbedtls_ssl_config config;
  mbedtls_entropy_context entropy;
  mbedtls_ctr_drbg_context random;
} session_t;

static void
roots_free(mrb_state *mrb, void *pointer)
{
  if (!pointer) return;
  mbedtls_x509_crt_free(pointer);
  mrb_free(mrb, pointer);
}

static void
session_free(mrb_state *mrb, void *pointer)
{
  session_t *session = pointer;
  if (!session) return;
  mbedtls_ssl_free(&session->ssl);
  mbedtls_ssl_config_free(&session->config);
  mbedtls_ctr_drbg_free(&session->random);
  mbedtls_entropy_free(&session->entropy);
  mrb_free(mrb, session);
}

static const struct mrb_data_type roots_type = { "TLSNative::Roots", roots_free };
static const struct mrb_data_type session_type = { "TLSNative::Session", session_free };

static mrb_noreturn void
raise_code(mrb_state *mrb, const char *action, int code)
{
  char message[160];
  mbedtls_strerror(code, message, sizeof(message));
  mrb_raisef(mrb, mrb_class_get_under(mrb, mrb_module_get(mrb, "TLSNative"), "Error"), "%s: %s", action, message);
}

static mrb_value
roots_initialize(mrb_state *mrb, mrb_value self)
{
  mrb_data_init(self, NULL, &roots_type);
  mbedtls_x509_crt *chain = mrb_malloc(mrb, sizeof(*chain));
  mbedtls_x509_crt_init(chain);
  mrb_data_init(self, chain, &roots_type);
  return self;
}

static mrb_value
roots_add(mrb_state *mrb, mrb_value self)
{
  mrb_value pem;
  mrb_get_args(mrb, "S", &pem);
  mbedtls_x509_crt *chain = mrb_data_get_ptr(mrb, self, &roots_type);
  int result = mbedtls_x509_crt_parse(chain, (const unsigned char*)RSTRING_CSTR(mrb, pem), RSTRING_LEN(pem) + 1);
  if (result < 0) raise_code(mrb, "certificate", result);
  return self;
}

static int
send_bytes(void *context, const unsigned char *bytes, size_t length)
{
  session_t *session = context;
  ssize_t sent = send(session->fd, bytes, length, MSG_DONTWAIT | MSG_NOSIGNAL);
  if (sent >= 0) return (int)sent;
  if (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR) return MBEDTLS_ERR_SSL_WANT_WRITE;
  session->saved_errno = errno;
  return MBEDTLS_ERR_SSL_INTERNAL_ERROR;
}

static int
receive_bytes(void *context, unsigned char *bytes, size_t length)
{
  session_t *session = context;
  ssize_t received = recv(session->fd, bytes, length, MSG_DONTWAIT);
  if (received >= 0) return (int)received;
  if (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR) return MBEDTLS_ERR_SSL_WANT_READ;
  session->saved_errno = errno;
  return MBEDTLS_ERR_SSL_INTERNAL_ERROR;
}

static int
ignore_hostname(void *context, mbedtls_x509_crt *certificate, int depth, uint32_t *flags)
{
  session_t *session = context;
  if (!session->verify_hostname) *flags &= ~MBEDTLS_X509_BADCERT_CN_MISMATCH;
  return 0;
}

static mrb_value
session_initialize(mrb_state *mrb, mrb_value self)
{
  mrb_int fd;
  mrb_value roots, hostname;
  mrb_bool verify_hostname;
  mrb_get_args(mrb, "ioob", &fd, &roots, &hostname, &verify_hostname);
  mbedtls_x509_crt *chain = mrb_nil_p(roots) ? NULL : mrb_data_get_ptr(mrb, roots, &roots_type);
  const char *name = mrb_nil_p(hostname) ? NULL : mrb_string_value_cstr(mrb, &hostname);
  mrb_data_init(self, NULL, &session_type);
  session_t *session = mrb_calloc(mrb, 1, sizeof(*session));
  session->fd = (int)fd;
  session->verify_hostname = verify_hostname;
  mbedtls_ssl_init(&session->ssl);
  mbedtls_ssl_config_init(&session->config);
  mbedtls_ctr_drbg_init(&session->random);
  mbedtls_entropy_init(&session->entropy);
  mrb_data_init(self, session, &session_type);
  mrb_iv_set(mrb, self, MRB_IVSYM(roots), roots);

  int result = mbedtls_ctr_drbg_seed(&session->random, mbedtls_entropy_func, &session->entropy, NULL, 0);
  if (result != 0) raise_code(mrb, "random", result);
  result = mbedtls_ssl_config_defaults(&session->config, MBEDTLS_SSL_IS_CLIENT, MBEDTLS_SSL_TRANSPORT_STREAM, MBEDTLS_SSL_PRESET_DEFAULT);
  if (result != 0) raise_code(mrb, "config", result);
  mbedtls_ssl_conf_rng(&session->config, mbedtls_ctr_drbg_random, &session->random);
  if (chain) {
    mbedtls_ssl_conf_authmode(&session->config, MBEDTLS_SSL_VERIFY_REQUIRED);
    mbedtls_ssl_conf_ca_chain(&session->config, chain, NULL);
    mbedtls_ssl_conf_verify(&session->config, ignore_hostname, session);
  }
  else {
    mbedtls_ssl_conf_authmode(&session->config, MBEDTLS_SSL_VERIFY_NONE);
  }
  result = mbedtls_ssl_setup(&session->ssl, &session->config);
  if (result != 0) raise_code(mrb, "setup", result);
  result = mbedtls_ssl_set_hostname(&session->ssl, name);
  if (result != 0) raise_code(mrb, "hostname", result);
  mbedtls_ssl_set_bio(&session->ssl, session, send_bytes, receive_bytes, NULL);
  return self;
}

static mrb_value
pending_or_raise(mrb_state *mrb, session_t *session, const char *action, int result)
{
  if (result == MBEDTLS_ERR_SSL_WANT_READ) return mrb_symbol_value(MRB_SYM(wait_readable));
  if (result == MBEDTLS_ERR_SSL_WANT_WRITE) return mrb_symbol_value(MRB_SYM(wait_writable));
  if (session->saved_errno) {
    errno = session->saved_errno;
    session->saved_errno = 0;
    mrb_sys_fail(mrb, action);
  }
  if (result == MBEDTLS_ERR_X509_CERT_VERIFY_FAILED) {
    char reasons[512];
    int length = mbedtls_x509_crt_verify_info(reasons, sizeof(reasons), "", mbedtls_ssl_get_verify_result(&session->ssl));
    while (length > 0 && reasons[length - 1] == '\n') length--;
    mrb_value reason = mrb_str_new(mrb, reasons, length < 0 ? 0 : length);
    mrb_raisef(mrb, mrb_class_get_under(mrb, mrb_module_get(mrb, "TLSNative"), "Error"), "certificate verify failed (%v)", reason);
  }
  raise_code(mrb, action, result);
}

static mrb_value
session_handshake(mrb_state *mrb, mrb_value self)
{
  session_t *session = mrb_data_get_ptr(mrb, self, &session_type);
  int result = mbedtls_ssl_handshake(&session->ssl);
  return result == 0 ? mrb_true_value() : pending_or_raise(mrb, session, "SSL_connect", result);
}

static mrb_value
session_read(mrb_state *mrb, mrb_value self)
{
  mrb_int length;
  mrb_get_args(mrb, "i", &length);
  session_t *session = mrb_data_get_ptr(mrb, self, &session_type);
  if (length <= 0) mrb_raise(mrb, E_ARGUMENT_ERROR, "length must be positive");
  mrb_value bytes = mrb_str_new(mrb, NULL, length);
  int result = mbedtls_ssl_read(&session->ssl, (unsigned char*)RSTRING_PTR(bytes), (size_t)length);
  if (result > 0) return mrb_str_resize(mrb, bytes, result);
  if (result == MBEDTLS_ERR_SSL_PEER_CLOSE_NOTIFY) return mrb_nil_value();
  if (result == 0) {
    mrb_raise(mrb, mrb_class_get_under(mrb, mrb_module_get(mrb, "TLSNative"), "Error"), "SSL_read: unexpected eof while reading");
  }
  return pending_or_raise(mrb, session, "SSL_read", result);
}

static mrb_value
session_write(mrb_state *mrb, mrb_value self)
{
  mrb_value bytes;
  mrb_get_args(mrb, "S", &bytes);
  session_t *session = mrb_data_get_ptr(mrb, self, &session_type);
  if (RSTRING_LEN(bytes) == 0) return mrb_fixnum_value(0);
  int result = mbedtls_ssl_write(&session->ssl, (const unsigned char*)RSTRING_PTR(bytes), RSTRING_LEN(bytes));
  return result >= 0 ? mrb_fixnum_value(result) : pending_or_raise(mrb, session, "SSL_write", result);
}

static mrb_value
session_close_notify(mrb_state *mrb, mrb_value self)
{
  session_t *session = mrb_data_get_ptr(mrb, self, &session_type);
  mbedtls_ssl_close_notify(&session->ssl);
  return mrb_nil_value();
}

static mrb_value
session_pending(mrb_state *mrb, mrb_value self)
{
  session_t *session = mrb_data_get_ptr(mrb, self, &session_type);
  return mrb_fixnum_value((mrb_int)mbedtls_ssl_get_bytes_avail(&session->ssl));
}

static mrb_value
session_version(mrb_state *mrb, mrb_value self)
{
  session_t *session = mrb_data_get_ptr(mrb, self, &session_type);
  return mrb_str_new_cstr(mrb, mbedtls_ssl_get_version(&session->ssl));
}

static mrb_value
session_cipher(mrb_state *mrb, mrb_value self)
{
  session_t *session = mrb_data_get_ptr(mrb, self, &session_type);
  const char *name = mbedtls_ssl_get_ciphersuite(&session->ssl);
  return name ? mrb_str_new_cstr(mrb, name) : mrb_nil_value();
}

static mrb_value
session_peer_der(mrb_state *mrb, mrb_value self)
{
  session_t *session = mrb_data_get_ptr(mrb, self, &session_type);
  const mbedtls_x509_crt *peer = mbedtls_ssl_get_peer_cert(&session->ssl);
  return peer ? mrb_str_new(mrb, (const char*)peer->raw.p, peer->raw.len) : mrb_nil_value();
}

static mrb_value
session_named_p(mrb_state *mrb, mrb_value self)
{
  const char *name;
  mrb_get_args(mrb, "z", &name);
  session_t *session = mrb_data_get_ptr(mrb, self, &session_type);
  mbedtls_x509_crt *peer = (mbedtls_x509_crt*)mbedtls_ssl_get_peer_cert(&session->ssl);
  if (!peer) return mrb_false_value();
  uint32_t flags = 0;
  mbedtls_x509_crt_verify(peer, peer, NULL, name, &flags, NULL, NULL);
  return mrb_bool_value((flags & MBEDTLS_X509_BADCERT_CN_MISMATCH) == 0);
}

void
mrb_picoruby_openssl_ssl_gem_init(mrb_state *mrb)
{
  struct RClass *module = mrb_define_module(mrb, "TLSNative");
  mrb_define_class_under(mrb, module, "Error", E_STANDARD_ERROR);
  struct RClass *roots = mrb_define_class_under(mrb, module, "Roots", mrb->object_class);
  MRB_SET_INSTANCE_TT(roots, MRB_TT_CDATA);
  mrb_define_method(mrb, roots, "initialize", roots_initialize, MRB_ARGS_NONE());
  mrb_define_method(mrb, roots, "add", roots_add, MRB_ARGS_REQ(1));
  struct RClass *session = mrb_define_class_under(mrb, module, "Session", mrb->object_class);
  MRB_SET_INSTANCE_TT(session, MRB_TT_CDATA);
  mrb_define_method(mrb, session, "initialize", session_initialize, MRB_ARGS_REQ(4));
  mrb_define_method(mrb, session, "handshake", session_handshake, MRB_ARGS_NONE());
  mrb_define_method(mrb, session, "read", session_read, MRB_ARGS_REQ(1));
  mrb_define_method(mrb, session, "write", session_write, MRB_ARGS_REQ(1));
  mrb_define_method(mrb, session, "close_notify", session_close_notify, MRB_ARGS_NONE());
  mrb_define_method(mrb, session, "pending", session_pending, MRB_ARGS_NONE());
  mrb_define_method(mrb, session, "version", session_version, MRB_ARGS_NONE());
  mrb_define_method(mrb, session, "cipher", session_cipher, MRB_ARGS_NONE());
  mrb_define_method(mrb, session, "peer_der", session_peer_der, MRB_ARGS_NONE());
  mrb_define_method(mrb, session, "named?", session_named_p, MRB_ARGS_REQ(1));
}

void
mrb_picoruby_openssl_ssl_gem_final(mrb_state *mrb)
{
}
