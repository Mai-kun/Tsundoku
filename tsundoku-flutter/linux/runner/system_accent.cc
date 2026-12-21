#include "system_accent.h"

#include <initializer_list>

namespace {

constexpr auto kPortal = "org.freedesktop.portal.Desktop";
constexpr auto kPath = "/org/freedesktop/portal/desktop";
constexpr auto kSettings = "org.freedesktop.portal.Settings";
constexpr auto kAppearance = "org.freedesktop.appearance";
constexpr auto kAccent = "accent-color";

// Only a subscribed settings view or active system accent needs notifications.
struct Watch {
  GDBusConnection* bus;
  guint subscription = 0;

  void Stop() {
    if (subscription) {
      g_dbus_connection_signal_unsubscribe(bus, subscription);
      subscription = 0;
    }
  }

  ~Watch() {
    Stop();
    g_object_unref(bus);
  }
};

void SettingChanged(GDBusConnection*, const gchar*, const gchar*, const gchar*,
                    const gchar*, GVariant* args, gpointer channel) {
  if (!g_variant_is_of_type(args, G_VARIANT_TYPE("(ssv)"))) return;
  const gchar* key;
  g_variant_get_child(args, 1, "&s", &key);
  if (g_str_equal(key, kAccent)) {
    fl_method_channel_invoke_method(FL_METHOD_CHANNEL(channel), "changed",
                                    nullptr, nullptr, nullptr, nullptr);
  }
}

FlValue* DecodeAccent(GVariant* reply) {
  if (!reply) return nullptr;
  g_autoptr(GVariant) value = nullptr;
  g_variant_get(reply, "(v)", &value);
  if (!g_variant_is_of_type(value, G_VARIANT_TYPE("(ddd)"))) return nullptr;
  double r, g, b;
  g_variant_get(value, "(ddd)", &r, &g, &b);
  int rgb = 0;
  for (double component : {r, g, b}) {
    // Out-of-range triples, including the portal's unset sentinel, fall back.
    if (!(component >= 0 && component <= 1)) return nullptr;
    rgb = (rgb << 8) | static_cast<int>(component * 255 + 0.5);
  }
  return fl_value_new_int(rgb);
}

void ReadFinished(GObject* bus, GAsyncResult* result, gpointer data) {
  g_autoptr(FlMethodCall) call = FL_METHOD_CALL(data);
  g_autoptr(GVariant) reply = g_dbus_connection_call_finish(
      G_DBUS_CONNECTION(bus), result, nullptr);
  g_autoptr(FlValue) color = DecodeAccent(reply);
  fl_method_call_respond_success(call, color, nullptr);
}

void HandleAccent(FlMethodChannel* channel, FlMethodCall* call, gpointer data) {
  auto* watch = static_cast<Watch*>(data);
  const gchar* method = fl_method_call_get_name(call);
  if (g_str_equal(method, "stop")) {
    watch->Stop();
    fl_method_call_respond_success(call, nullptr, nullptr);
  } else if (g_str_equal(method, "read")) {
    if (!watch->subscription) {
      watch->subscription = g_dbus_connection_signal_subscribe(
          watch->bus, kPortal, kSettings, "SettingChanged", kPath, kAppearance,
          G_DBUS_SIGNAL_FLAGS_NONE, SettingChanged, channel, nullptr);
    }
    // The pending reply owns only its method call, never a view or Watch.
    g_dbus_connection_call(
        watch->bus, kPortal, kPath, kSettings, "ReadOne",
        g_variant_new("(ss)", kAppearance, kAccent), G_VARIANT_TYPE("(v)"),
        G_DBUS_CALL_FLAGS_NO_AUTO_START, 1000, nullptr, ReadFinished,
        g_object_ref(call));
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
  }
}
}  // namespace

void register_system_accent(FlView* view, GDBusConnection* bus) {
  if (!bus) return;
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  g_autoptr(FlMethodChannel) channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "dev.tsundoku/system_accent", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      channel, HandleAccent, new Watch{G_DBUS_CONNECTION(g_object_ref(bus))},
      [](gpointer data) { delete static_cast<Watch*>(data); });
}
