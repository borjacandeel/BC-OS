#pragma once
// Protocolo wlr-gamma-control-unstable-v1 (lo entienden sway y Hyprland): cambiar la curva de color de cada pantalla.
// Son cuatro mensajes: se escriben aquí a mano en lugar de generar el código con wayland-scanner.
#include <wayland-util.h>

extern "C" const wl_interface wl_output_interface;
namespace gammaproto {
extern const wl_interface control;
inline const wl_interface *types[] = {nullptr, &control, &wl_output_interface};
inline const wl_message controlReq[] = {{"set_gamma", "h", types}, {"destroy", "", types}};
inline const wl_message controlEv[] = {{"gamma_size", "u", types}, {"failed", "", types}};
inline const wl_message managerReq[] = {{"get_gamma_control", "no", types + 1}, {"destroy", "", types}};
inline const wl_interface control = {"zwlr_gamma_control_v1", 1, 2, controlReq, 2, controlEv};
inline const wl_interface manager = {"zwlr_gamma_control_manager_v1", 1, 2, managerReq, 0, nullptr};
}
