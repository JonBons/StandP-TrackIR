#pragma once
#include <memory>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/string.hpp>

namespace trackir { class TrackingEngine; }

class SPTrackIR : public godot::RefCounted {
    GDCLASS(SPTrackIR, godot::RefCounted)
protected:
    static void _bind_methods();

public:
    SPTrackIR();
    ~SPTrackIR() override;

    // window_handle: native HWND as int (DisplayServer.window_get_native_handle)
    bool start(int64_t window_handle, const godot::String &config_path);
    void stop();
    void recenter();
    godot::String get_last_error() const;
    // {state:String, connected:bool, frame:int, yaw,pitch,roll (deg), x,y,z (cm)}
    godot::Dictionary get_snapshot() const;

private:
    std::unique_ptr<trackir::TrackingEngine> engine_;
    std::string last_error_;
};
