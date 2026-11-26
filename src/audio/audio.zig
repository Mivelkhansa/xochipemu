const std = @import("std");
const sdl3 = @import("sdl3");
const chip = @import("../processor/state.zig");

const host_sample_rate: f32 = 44100.0;

pub const Audio = struct {
    stream: *sdl3.SDL_AudioStream,
    sample_pos: f32 = 0.0,

    pub fn init() !Audio {
        if (!sdl3.SDL_InitSubSystem(sdl3.SDL_INIT_AUDIO)) {
            return error.SdlAudioInitFailed;
        }

        const spec = sdl3.SDL_AudioSpec{
            .format = sdl3.SDL_AUDIO_F32,
            .channels = 1,
            .freq = @intFromFloat(host_sample_rate),
        };

        const stream = sdl3.SDL_OpenAudioDeviceStream(
            sdl3.SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK,
            &spec,
            null,
            null,
        ) orelse return error.SdlAudioOpenFailed;

        _ = sdl3.SDL_ResumeAudioStreamDevice(stream);

        return Audio{
            .stream = stream,
        };
    }

    pub fn deinit(self: *Audio) void {
        sdl3.SDL_DestroyAudioStream(self.stream);
    }

    pub fn update(self: *Audio, chips: *const chip.ChipState) void {
        const target_queued_bytes: i32 = 1500 * @sizeOf(f32);
        const queued = sdl3.SDL_GetAudioStreamQueued(self.stream);
        if (queued < 0 or queued >= target_queued_bytes) return;

        const diff: usize = @intCast(target_queued_bytes - queued);
        const samples_needed = diff / @sizeOf(f32);
        if (samples_needed == 0) return;

        var buf: [1500]f32 = undefined;
        const count: usize = @min(samples_needed, buf.len);

        if (chips.sound_timer == 0) {
            self.sample_pos = 0.0;
            @memset(buf[0..count], 0.0);
        } else {
            const pitch_exp = (@as(f32, @floatFromInt(chips.pitch)) - 64.0) / 48.0;
            const xo_rate = 4000.0 * std.math.pow(f32, 2.0, pitch_exp);
            const step = xo_rate / host_sample_rate;

            for (0..count) |i| {
                const bit_idx: usize = @intFromFloat(self.sample_pos);
                const byte_idx = (bit_idx >> 3) & 0x0F;
                const bit_offset: u3 = @intCast(7 - (bit_idx & 0x07));
                const bit = (chips.audio_buffer[byte_idx] >> bit_offset) & 1;

                buf[i] = if (bit == 1) 0.15 else -0.15;

                self.sample_pos += step;
                if (self.sample_pos >= 128.0) {
                    self.sample_pos = @mod(self.sample_pos, 128.0);
                }
            }
        }

        const byte_len: c_int = @as(c_int, @intCast(count)) * @sizeOf(f32);
        _ = sdl3.SDL_PutAudioStreamData(self.stream, &buf, byte_len);
    }
};
