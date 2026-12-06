#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#include <gdk/gdkkeysyms.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#ifdef GDK_WINDOWING_WAYLAND
#include <gdk/gdkwayland.h>
#endif

#include "flutter/generated_plugin_registrant.h"

#ifdef ZUNO_WEBKIT
#include <webkit2/webkit2.h>

struct YoutubePlayer {
  GtkWindow* parent;
  GtkWidget* dialog;
  WebKitWebView* view;
  FlMethodChannel* channel;
  FlMethodCall* open_call;
  const gchar* result;
};

static void youtube_player_destroyed(GtkWidget*, YoutubePlayer* player) {
  g_autoptr(FlValue) result = fl_value_new_string(player->result);
  fl_method_call_respond_success(player->open_call, result, nullptr);
  g_clear_object(&player->open_call);
  player->dialog = nullptr;
  player->view = nullptr;
}

static void youtube_player_message(WebKitUserContentManager* manager,
                                   WebKitJavascriptResult* message,
                                   YoutubePlayer* player) {
  if (player->view == nullptr ||
      manager != webkit_web_view_get_user_content_manager(player->view)) return;
  g_autofree gchar* event =
      jsc_value_to_string(webkit_javascript_result_get_js_value(message));
  if (g_strcmp0(event, "ready") == 0) {
    fl_method_channel_invoke_method(player->channel, "ready", nullptr, nullptr,
                                    nullptr, nullptr);
  } else if (g_strcmp0(event, "playing") == 0 || g_strcmp0(event, "paused") == 0) {
    g_autoptr(FlValue) playing = fl_value_new_bool(g_strcmp0(event, "playing") == 0);
    fl_method_channel_invoke_method(player->channel, "playing", playing, nullptr,
                                    nullptr, nullptr);
  } else if (g_strcmp0(event, "buffering") == 0) {
    fl_method_channel_invoke_method(player->channel, "buffering", nullptr, nullptr,
                                    nullptr, nullptr);
  } else if (g_str_has_prefix(event, "position:")) {
    gchar* end = nullptr;
    gint64 ms = g_ascii_strtoll(event + 9, &end, 10);
    if (end != event + 9 && *end == 0 && ms >= 0) {
      g_autoptr(FlValue) position = fl_value_new_int(ms);
      fl_method_channel_invoke_method(player->channel, "position", position,
                                     nullptr, nullptr, nullptr);
    }
  } else if (g_str_has_prefix(event, "duration:")) {
    gchar* end = nullptr;
    gint64 ms = g_ascii_strtoll(event + 9, &end, 10);
    if (end != event + 9 && *end == 0 && ms > 0) {
      g_autoptr(FlValue) duration = fl_value_new_int(ms);
      fl_method_channel_invoke_method(player->channel, "duration", duration,
                                      nullptr, nullptr, nullptr);
    }
  } else if (g_strcmp0(event, "ended") == 0 || g_strcmp0(event, "error") == 0) {
    player->result = g_strcmp0(event, "ended") == 0 ? "ended" : "unavailable";
    gtk_widget_destroy(player->dialog);
  }
}

static gboolean youtube_player_load_failed(WebKitWebView* view, WebKitLoadEvent,
                                           gchar*, GError*,
                                           YoutubePlayer* player) {
  if (player->dialog != nullptr && view == player->view) {
    player->result = "unavailable";
    gtk_widget_destroy(player->dialog);
  }
  return TRUE;
}

static void youtube_player_method(FlMethodChannel*, FlMethodCall* call,
                                  gpointer data) {
  auto* player = static_cast<YoutubePlayer*>(data);
  const gchar* method = fl_method_call_get_name(call);
  if (g_strcmp0(method, "close") == 0) {
    if (player->dialog != nullptr) gtk_widget_destroy(player->dialog);
    fl_method_call_respond_success(call, nullptr, nullptr);
    return;
  }
  if (g_strcmp0(method, "run") == 0) {
    FlValue* args = fl_method_call_get_args(call);
    if (player->view != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_STRING) {
      webkit_web_view_evaluate_javascript(player->view, fl_value_get_string(args),
                                         -1, nullptr, nullptr, nullptr,
                                         nullptr, nullptr);
    }
    fl_method_call_respond_success(call, nullptr, nullptr);
    return;
  }
  if (g_strcmp0(method, "open") != 0) {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }

  FlValue* args = fl_method_call_get_args(call);
  FlValue* html = fl_value_lookup_string(args, "html");
  FlValue* origin = fl_value_lookup_string(args, "origin");
  if (html == nullptr || origin == nullptr ||
      fl_value_get_type(html) != FL_VALUE_TYPE_STRING ||
      fl_value_get_type(origin) != FL_VALUE_TYPE_STRING) {
    fl_method_call_respond_error(call, "bad_arguments", "Missing player page",
                                 nullptr, nullptr);
    return;
  }

  if (player->dialog != nullptr) gtk_widget_destroy(player->dialog);
  player->open_call = FL_METHOD_CALL(g_object_ref(call));
  player->result = "closed";
  player->dialog = gtk_window_new(GTK_WINDOW_TOPLEVEL);
  gtk_window_set_decorated(GTK_WINDOW(player->dialog), FALSE);
  gtk_window_set_skip_taskbar_hint(GTK_WINDOW(player->dialog), TRUE);
  gtk_window_set_skip_pager_hint(GTK_WINDOW(player->dialog), TRUE);
  gtk_window_set_accept_focus(GTK_WINDOW(player->dialog), FALSE);
  gtk_window_set_keep_below(GTK_WINDOW(player->dialog), TRUE);
  gtk_window_set_default_size(GTK_WINDOW(player->dialog), 240, 220);
  gint px = 0, py = 0;
  if (player->parent != nullptr) {
    gtk_window_get_position(player->parent, &px, &py);
  }
  gtk_window_move(GTK_WINDOW(player->dialog), px + 60, py + 60);
  gtk_widget_set_opacity(player->dialog, 0.0);
  g_signal_connect(player->dialog, "map-event",
                   G_CALLBACK(+[](GtkWidget* w, GdkEvent*, gpointer) -> gboolean {
                     if (GdkWindow* gw = gtk_widget_get_window(w)) {
                       gdk_window_lower(gw);
                     }
                     return FALSE;
                   }),
                   nullptr);
  g_signal_connect(player->dialog, "destroy",
                   G_CALLBACK(youtube_player_destroyed), player);

  g_autoptr(WebKitUserContentManager) manager = webkit_user_content_manager_new();
  g_signal_connect(manager, "script-message-received::zunoYouTube",
                   G_CALLBACK(youtube_player_message), player);
  webkit_user_content_manager_register_script_message_handler(manager, "zunoYouTube");
  player->view = WEBKIT_WEB_VIEW(webkit_web_view_new_with_user_content_manager(manager));
  webkit_settings_set_media_playback_requires_user_gesture(
      webkit_web_view_get_settings(player->view), FALSE);
  g_signal_connect(player->view, "load-failed",
                   G_CALLBACK(youtube_player_load_failed), player);
  gtk_widget_set_size_request(GTK_WIDGET(player->view), 320, 240);
  gtk_container_add(GTK_CONTAINER(player->dialog), GTK_WIDGET(player->view));
  gtk_widget_show_all(player->dialog);
  webkit_web_view_load_html(player->view, fl_value_get_string(html),
                           fl_value_get_string(origin));
}

static void register_youtube_player(FlView* view, GtkWindow* parent) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "zuno/youtube_player", FL_METHOD_CODEC(codec));
  auto* player = new YoutubePlayer{parent, nullptr, nullptr, channel, nullptr, nullptr};
  fl_method_channel_set_method_call_handler(
      channel, youtube_player_method, player,
      [](gpointer data) {
        auto* player = static_cast<YoutubePlayer*>(data);
        if (player->dialog != nullptr) gtk_widget_destroy(player->dialog);
        delete player;
      });
  g_object_set_data_full(G_OBJECT(view), "zuno-youtube-channel", channel,
                         g_object_unref);
}
#endif

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Flutter's GTK raw-key handler loses Scroll Lock when it synchronizes
// modifiers. Zuno has no Scroll Lock shortcut, so consume it before Flutter.
static gboolean filter_scroll_lock(GtkWidget*, GdkEventKey* event, gpointer) {
  return event->keyval == GDK_KEY_Scroll_Lock;
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));

  // Use a header bar when running in GNOME as this is the common style used
  // by applications and is the setup most users will be using (e.g. Ubuntu
  // desktop).
  // If running on X and not using GNOME then just use a traditional title bar
  // in case the window manager does more exotic layout, e.g. tiling.
  // If running on Wayland assume the header bar will work (may need changing
  // if future cases occur).
  gboolean use_header_bar = TRUE;

#ifdef GDK_WINDOWING_X11
  GdkScreen* screen = gtk_window_get_screen(window);
  if (GDK_IS_X11_SCREEN(screen)) {
    const gchar* wm_name = gdk_x11_screen_get_window_manager_name(screen);
    if (g_strcmp0(wm_name, "GNOME Shell") != 0) {
      use_header_bar = FALSE;
    }
  }
#endif

#ifdef GDK_WINDOWING_WAYLAND
  GdkDisplay* display = gtk_widget_get_display(GTK_WIDGET(window));
  if (GDK_IS_WAYLAND_DISPLAY(display)) {
    // Check the XDG_CURRENT_DESKTOP environment variable to determine the
    // desktop environment.
    const gchar* current_desktop = g_getenv("XDG_CURRENT_DESKTOP");
    if (current_desktop != NULL && g_str_has_prefix(current_desktop, "GNOME")) {
      use_header_bar = TRUE;
    } else {
      use_header_bar = FALSE;
    }
  }
#endif

  if (use_header_bar) {
    GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
    gtk_widget_show(GTK_WIDGET(header_bar));
    gtk_header_bar_set_title(header_bar, "harmonymusic");
    gtk_header_bar_set_show_close_button(header_bar, TRUE);
    gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));
  } else {
    gtk_window_set_title(window, "harmonymusic");
  }

  gtk_window_set_default_size(window, 1280, 720);
  gtk_widget_show(GTK_WIDGET(window));

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  g_signal_connect(view, "key-press-event", G_CALLBACK(filter_scroll_lock),
                   nullptr);
  g_signal_connect(view, "key-release-event", G_CALLBACK(filter_scroll_lock),
                   nullptr);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));
#ifdef ZUNO_WEBKIT
  register_youtube_player(view, window);
#endif

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application, gchar*** arguments, int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
     g_warning("Failed to register: %s", error->message);
     *exit_status = 1;
     return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line = my_application_local_command_line;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID,
                                     "flags", G_APPLICATION_NON_UNIQUE,
                                     nullptr));
}
