// SPDX-License-Identifier: GPL-3.0-only
//! Platform-independent geometry and interaction policy for LegacyRS.
#![cfg_attr(target_os = "ios", no_std)]

#[cfg(target_os = "ios")]
#[panic_handler]
fn panic(_: &core::panic::PanicInfo<'_>) -> ! {
    unsafe extern "C" {
        fn abort() -> !;
    }
    unsafe { abort() }
}
#[repr(C)]
#[derive(Clone, Copy, Debug)]
pub struct Rect {
    pub x: f32,
    pub y: f32,
    pub width: f32,
    pub height: f32,
}

#[repr(C)]
#[derive(Clone, Copy, Debug)]
pub struct Layout {
    pub card: Rect,
    pub screenshot: Rect,
    pub clear_all: Rect,
    pub stride: f32,
    pub radius: f32,
}

fn layout(width: f32, height: f32) -> Layout {
    let top = (height * 0.105).max(28.0);
    let bottom = (height * 0.13).max(56.0);
    let actions = 42.0;
    let gap = 18.0;
    let card_height = (height - top - bottom - actions - gap).max(80.0);
    let scale = (card_height / height).min(0.68);
    let card_width = width * scale;
    let card_height = height * scale;
    let card = Rect {
        x: (width - card_width) / 2.0,
        y: top,
        width: card_width,
        height: card_height,
    };
    let button_width = ((width - 48.0) / 2.0).min(144.0);
    let button_x = (width - 2.0 * button_width - 12.0) / 2.0;
    let button_y = top + card_height + gap;
    Layout {
        card,
        screenshot: Rect {
            x: button_x,
            y: button_y,
            width: button_width,
            height: actions,
        },
        clear_all: Rect {
            x: button_x + button_width + 12.0,
            y: button_y,
            width: button_width,
            height: actions,
        },
        stride: (card_width + 14.0) as u32 as f32,
        radius: 22.0,
    }
}

// Integer scalar arguments avoid differences between the legacy ARM and Rust
// floating-point calling conventions. The repr(C) output has float fields.
#[no_mangle]
pub extern "C" fn lrs_layout(width: u32, height: u32, output: &mut Layout) {
    *output = layout(width as f32, height as f32);
}

#[no_mangle]
pub extern "C" fn lrs_page(offset: i32, stride: u32, count: u32) -> u32 {
    if count == 0 || stride == 0 {
        return 0;
    }
    let offset = offset.max(0) as u64;
    (((offset + (stride / 2) as u64) / stride as u64) as u32).min(count - 1)
}

#[no_mangle]
pub extern "C" fn lrs_should_dismiss(distance: i32, velocity: i32, height: u32) -> bool {
    distance < -(height as i32 / 5) || (distance < -20 && velocity < -600)
}

/// The Monet table is indexed by style, hue, mode, then role.
#[no_mangle]
pub extern "C" fn lrs_color_offset(style: u32, hue: u32, dark: bool, roles: u32, role: u32) -> u32 {
    (((style.min(3) * 360 + hue % 360) * 2 + dark as u32) * roles) + role
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn layout_fits_legacy_phones() {
        for (w, h) in [(320., 480.), (320., 568.), (375., 667.), (568., 320.)] {
            let l = layout(w, h);
            assert!((l.card.width / w - l.card.height / h).abs() < 0.001);
            assert!(l.card.width < w && l.stride < w);
            assert!(l.card.y + l.card.height < l.screenshot.y);
            assert!(l.clear_all.y + l.clear_all.height <= h);
        }
    }
    #[test]
    fn selection_and_swipe_thresholds() {
        assert_eq!(lrs_page(1000, 200, 3), 2);
        assert_eq!(lrs_page(-100, 200, 3), 0);
        assert_eq!(lrs_page(200, 200, 0), 0);
        assert!(lrs_should_dismiss(-90, 0, 300));
        assert!(!lrs_should_dismiss(-12, -800, 300));
        assert!(lrs_should_dismiss(-24, -800, 300));
    }
}
