// SPDX-License-Identifier: GPL-3.0-only
#include <stdbool.h>
#include <stdint.h>
typedef struct { float x, y, width, height; } LRSRect;
typedef struct { LRSRect card, screenshot, clear_all; float stride, radius; } LRSLayout;
void lrs_layout(uint32_t width, uint32_t height, LRSLayout *output);
uint32_t lrs_page(int32_t offset, uint32_t stride, uint32_t count);
bool lrs_should_dismiss(int32_t distance, int32_t velocity, uint32_t height);
uint32_t lrs_color_offset(uint32_t style, uint32_t hue, bool dark, uint32_t roles, uint32_t role);
