#include "ime_cursor.h"

#include <cmath>

namespace {

// Flutter owns the GtkIMMulticontext. Observe its GTK signals instead of
// creating a second input context, which would take keyboard input from it.
class ImeCursor {
 public:
  explicit ImeCursor(GtkWidget* view) : view_(view) {
    g_object_add_weak_pointer(G_OBJECT(view_),
                              reinterpret_cast<gpointer*>(&view_));
    auto* klass = g_type_class_ref(GTK_TYPE_IM_CONTEXT);
    surrounding_ = AddHook("retrieve-surrounding");
    preedit_ = AddHook("preedit-start");
    g_type_class_unref(klass);
  }

  ~ImeCursor() {
    g_signal_remove_emission_hook(surrounding_.signal, surrounding_.hook);
    g_signal_remove_emission_hook(preedit_.signal, preedit_.hook);
    if (context_ != nullptr) {
      g_object_remove_weak_pointer(G_OBJECT(context_),
                                   reinterpret_cast<gpointer*>(&context_));
    }
    if (view_ != nullptr) {
      g_object_remove_weak_pointer(G_OBJECT(view_),
                                   reinterpret_cast<gpointer*>(&view_));
    }
  }

  void SetRect(const double* edges) {
    has_rect_ = edges != nullptr;
    if (!has_rect_) return;
    rect_.x = static_cast<int>(std::floor(edges[0]));
    rect_.y = static_cast<int>(std::floor(edges[1]));
    rect_.width = static_cast<int>(std::ceil(edges[2])) - rect_.x;
    rect_.height = static_cast<int>(std::ceil(edges[3])) - rect_.y;
    pending_ = true;
    Apply();
  }

 private:
  struct Hook {
    guint signal;
    gulong hook;
  };

  Hook AddHook(const char* name) {
    const guint signal = g_signal_lookup(name, GTK_TYPE_IM_CONTEXT);
    const gulong hook =
        g_signal_add_emission_hook(signal, 0, OnInput, this, nullptr);
    return {signal, hook};
  }

  static gboolean OnInput(GSignalInvocationHint* hint, guint,
                          const GValue* values, gpointer data) {
    auto* self = static_cast<ImeCursor*>(data);
    auto* source = g_value_get_object(values);
    if (self->view_ == nullptr || !gtk_widget_has_focus(self->view_) ||
        !GTK_IS_IM_MULTICONTEXT(source))
      return TRUE;
    if (self->context_ == nullptr) {
      self->context_ = GTK_IM_CONTEXT(source);
      g_object_add_weak_pointer(G_OBJECT(source),
                                reinterpret_cast<gpointer*>(&self->context_));
      self->pending_ = true;
    }
    if (self->context_ == source &&
        (self->pending_ || hint->signal_id == self->preedit_.signal)) {
      self->Apply();
    }
    return TRUE;  // Keep observing; GTK handlers still process the signal.
  }

  void Apply() {
    if (!has_rect_ || context_ == nullptr || view_ == nullptr ||
        !gtk_widget_has_focus(view_))
      return;
    // GtkIMContext expects logical coordinates within the client GdkWindow.
    // A windowless FlView can be offset inside the widget owning that window.
    GdkWindow* window = gtk_widget_get_window(view_);
    if (window == nullptr) return;
    gpointer owner = nullptr;
    gdk_window_get_user_data(window, &owner);
    GdkRectangle area = rect_;
    if (!GTK_IS_WIDGET(owner) ||
        !gtk_widget_translate_coordinates(view_, GTK_WIDGET(owner), rect_.x,
                                          rect_.y, &area.x, &area.y))
      return;
    pending_ = false;
    gtk_im_context_set_cursor_location(context_, &area);
  }

  GtkWidget* view_;
  GtkIMContext* context_ = nullptr;
  GdkRectangle rect_{};
  bool has_rect_ = false;
  bool pending_ = false;
  Hook surrounding_{}, preedit_{};
};

}  // namespace

void register_ime_cursor(FlView* view) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  g_autoptr(FlMethodChannel) channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "kelivo/linux_ime_cursor", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      channel,
      [](FlMethodChannel*, FlMethodCall* call, gpointer data) {
        if (g_strcmp0(fl_method_call_get_name(call), "setCursorRect") != 0) {
          fl_method_call_respond_not_implemented(call, nullptr);
          return;
        }
        FlValue* args = fl_method_call_get_args(call);
        if (fl_value_get_type(args) == FL_VALUE_TYPE_NULL) {
          static_cast<ImeCursor*>(data)->SetRect(nullptr);
        } else if (fl_value_get_type(args) == FL_VALUE_TYPE_FLOAT_LIST &&
                   fl_value_get_length(args) == 4) {
          static_cast<ImeCursor*>(data)->SetRect(fl_value_get_float_list(args));
        } else {
          fl_method_call_respond_error(call, "invalid_rect",
                                       "Expected four rectangle edges", nullptr,
                                       nullptr);
          return;
        }
        fl_method_call_respond_success(call, nullptr, nullptr);
      },
      new ImeCursor(GTK_WIDGET(view)),
      [](gpointer data) { delete static_cast<ImeCursor*>(data); });
}
