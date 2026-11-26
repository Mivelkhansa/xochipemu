const std = @import("std");
const sdl3 = @import("sdl3");
const chip = @import("../processor/state.zig");

pub const Render = struct {
    pub const width: usize = 128;
    pub const height: usize = 64;

    pixelColor: u32 = 0xA0C080FF,
    backgroundColor: u32 = 0x101810FF,

    window: *sdl3.SDL_Window,
    renderer: *sdl3.SDL_Renderer,
    texture: *sdl3.SDL_Texture,
    pixels: [width * height]u32 = @splat(0x000000FF),

    pub fn init() !Render {
        const window = sdl3.SDL_CreateWindow(
            "CHIP-8",
            1024, // 64 * 16 (exact 2:1 ratio)
            512, // 32 * 16
            sdl3.SDL_WINDOW_RESIZABLE,
        ) orelse {
            std.debug.print("SDL_CreateWindow failed: {s}\n", .{sdl3.SDL_GetError()});
            return error.SdlError;
        };
        errdefer sdl3.SDL_DestroyWindow(window);

        const renderer = sdl3.SDL_CreateRenderer(window, null) orelse {
            std.debug.print("SDL_CreateRenderer failed: {s}\n", .{sdl3.SDL_GetError()});
            return error.SdlError;
        };
        errdefer sdl3.SDL_DestroyRenderer(renderer);

        _ = sdl3.SDL_SetRenderLogicalPresentation(
            renderer,
            @intCast(width),
            @intCast(height),
            sdl3.SDL_LOGICAL_PRESENTATION_LETTERBOX,
        );

        const texture = sdl3.SDL_CreateTexture(
            renderer,
            sdl3.SDL_PIXELFORMAT_RGBA8888,
            sdl3.SDL_TEXTUREACCESS_STREAMING,
            @intCast(width),
            @intCast(height),
        ) orelse {
            std.debug.print("SDL_CreateTexture failed: {s}\n", .{sdl3.SDL_GetError()});
            return error.SdlError;
        };
        errdefer sdl3.SDL_DestroyTexture(texture);

        _ = sdl3.SDL_SetTextureScaleMode(texture, sdl3.SDL_SCALEMODE_NEAREST);

        return .{
            .window = window,
            .renderer = renderer,
            .texture = texture,
        };
    }

    pub fn deinit(self: *Render) void {
        // Destroy in reverse order of creation
        sdl3.SDL_DestroyTexture(self.texture);
        sdl3.SDL_DestroyRenderer(self.renderer);
        sdl3.SDL_DestroyWindow(self.window);
    }

    pub fn draw(self: *Render, chips: chip.ChipState) void {
        const palette = [4]u32{
            self.backgroundColor, // 0: Background (0b00)
            self.pixelColor, // 1: Plane 0 (0b01)
            0xFF4A7856, // 2: Plane 1 (0b10)
            0xFFD8F0C8, // 3: Both planes overlap (0b11)
        };

        if (chips.isHighRes) {
            for (0..width * height) |i| {
                const color_idx: u2 = (@as(u2, @intCast(chips.planes[1][i] & 1)) << 1) |
                    @as(u2, @intCast(chips.planes[0][i] & 1));
                self.pixels[i] = palette[color_idx];
            }
        } else {
            for (0..64) |x| {
                for (0..32) |y| {
                    const idx = y * 64 + x;
                    const color_idx: u2 = (@as(u2, @intCast(chips.planes[1][idx] & 1)) << 1) |
                        @as(u2, @intCast(chips.planes[0][idx] & 1));
                    const color = palette[color_idx];

                    const dest_x = x * 2;
                    const dest_y = y * 2;

                    self.pixels[dest_y * width + dest_x] = color;
                    self.pixels[dest_y * width + dest_x + 1] = color;

                    self.pixels[(dest_y + 1) * width + dest_x] = color;
                    self.pixels[(dest_y + 1) * width + dest_x + 1] = color;
                }
            }
        }

        _ = sdl3.SDL_UpdateTexture(self.texture, null, &self.pixels, @intCast(width * @sizeOf(u32)));
        _ = sdl3.SDL_SetRenderDrawColor(self.renderer, 0, 0, 0, 255);
        _ = sdl3.SDL_RenderClear(self.renderer);
        _ = sdl3.SDL_RenderTexture(self.renderer, self.texture, null, null);
        _ = sdl3.SDL_RenderPresent(self.renderer);
    }
};
