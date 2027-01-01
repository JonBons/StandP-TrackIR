#include <algorithm>
#include "trackir_node.h"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/utility_functions.hpp>

#include "trackir/ConfigFile.h"
#include "trackir/NPClientProvider.h"
#include "trackir/TrackingEngine.h"

using namespace godot;

void SPTrackIR::_bind_methods() {
    ClassDB::bind_method(D_METHOD("start", "window_handle", "config_path"), &SPTrackIR::start);
    ClassDB::bind_method(D_METHOD("stop"), &SPTrackIR::stop);
    ClassDB::bind_method(D_METHOD("recenter"), &SPTrackIR::recenter);
    ClassDB::bind_method(D_METHOD("get_last_error"), &SPTrackIR::get_last_error);
    ClassDB::bind_method(D_METHOD("get_snapshot"), &SPTrackIR::get_snapshot);
}

namespace {
constexpr double kMaxYawDeg = 90.0;
constexpr double kMaxPitchDeg = 75.0;
} // namespace

SPTrackIR::SPTrackIR() {}
SPTrackIR::~SPTrackIR() { stop(); }

bool SPTrackIR::start(int64_t window_handle, const String &config_path) {
    stop();
    trackir::TrackingConfig cfg = trackir::DefaultConfig();
    if (!config_path.is_empty()) {
        cfg = trackir::LoadConfig(config_path.utf8().get_data()).config;
    }
    // Positional (lean) tracking is deliberately unsupported: it would give an
    // unfair advantage in PvP. Force it off regardless of the ini file.
    cfg.translation.enabled = false;
    // Hard limits on how far the view can be turned, whatever the ini says.
    cfg.rotation.maxYaw = std::min(cfg.rotation.maxYaw, kMaxYawDeg);
    cfg.rotation.maxPitch = std::min(cfg.rotation.maxPitch, kMaxPitchDeg);
    auto provider = std::make_unique<trackir::NPClientProvider>();
    provider->SetWindowHandle(reinterpret_cast<void *>(static_cast<intptr_t>(window_handle)));
    engine_ = std::make_unique<trackir::TrackingEngine>(cfg, std::move(provider));
    if (!engine_->Initialize()) {
        last_error_ = engine_->LastError();
        engine_.reset();
        return false;
    }
    engine_->Start();
    return true;
}

void SPTrackIR::stop() {
    if (engine_) {
        engine_->Stop();
        engine_->Shutdown();
        engine_.reset();
    }
}

void SPTrackIR::recenter() {
    if (engine_) engine_->Recenter();
}

String SPTrackIR::get_last_error() const { return String::utf8(last_error_.c_str()); }

Dictionary SPTrackIR::get_snapshot() const {
    Dictionary d;
    if (!engine_) {
        d["state"] = "Stopped";
        d["connected"] = false;
        return d;
    }
    trackir::Snapshot s = engine_->GetSnapshot();
    d["state"] = String(trackir::ToString(s.state));
    d["connected"] = s.connected;
    d["frame"] = (int64_t)s.frame;
    d["yaw"] = s.pose.yawDeg;
    d["pitch"] = s.pose.pitchDeg;
    d["roll"] = s.pose.rollDeg;
    d["x"] = 0.0; // translation intentionally not exposed (PvP fairness)
    d["y"] = 0.0;
    d["z"] = 0.0;
    return d;
}
