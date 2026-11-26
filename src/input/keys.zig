const std = @import("std");
const sdl3 = @import("sdl3");

pub fn mapKey(scancode: sdl3.SDL_Scancode) ?usize {
    return switch (scancode) {
        sdl3.SDL_SCANCODE_1 => 0x1,
        sdl3.SDL_SCANCODE_2 => 0x2,
        sdl3.SDL_SCANCODE_3 => 0x3,
        sdl3.SDL_SCANCODE_4 => 0xC,
        sdl3.SDL_SCANCODE_Q => 0x4,
        sdl3.SDL_SCANCODE_W => 0x5,
        sdl3.SDL_SCANCODE_E => 0x6,
        sdl3.SDL_SCANCODE_R => 0xD,
        sdl3.SDL_SCANCODE_A => 0x7,
        sdl3.SDL_SCANCODE_S => 0x8,
        sdl3.SDL_SCANCODE_D => 0x9,
        sdl3.SDL_SCANCODE_F => 0xE,
        sdl3.SDL_SCANCODE_Z => 0xA,
        sdl3.SDL_SCANCODE_X => 0x0,
        sdl3.SDL_SCANCODE_C => 0xB,
        sdl3.SDL_SCANCODE_V => 0xF,
        else => null,
    };
}
