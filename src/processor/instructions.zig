const std = @import("std");
const state = @import("state.zig");

fn skipNextInstruction(self: *state.ChipState) void {
    const next_op: u16 = (@as(u16, self.memory[self.pc]) << 8) | self.memory[self.pc +% 1];
    if (next_op == 0xF000) {
        self.pc +%= 4;
    } else {
        self.pc +%= 2;
    }
}

pub fn decode(self: *state.ChipState, opcode: u16) void {
    // Operand extraction
    const x: usize = @intCast((opcode >> 8) & 0x0F);
    const y: usize = @intCast((opcode >> 4) & 0x0F);
    const n: u4 = @truncate(opcode);
    const nn: u8 = @truncate(opcode);
    const nnn: u12 = @truncate(opcode);

    switch (opcode & 0xF000) {
        // =================
        // XO-CHIP
        // =================

        0x0000 => switch (opcode & 0x00FF) {
            // 00E0 - CLS
            0xE0 => {
                for (0..2) |p| {
                    if ((self.active_planes & (@as(u2, 1) << @intCast(p))) != 0) {
                        @memset(&self.planes[p], 0);
                    }
                }
            },

            // 00EE - RET
            0xEE => {
                if (self.sp == 0) return;
                self.sp -= 1;
                self.pc = self.stack[self.sp];
            },

            // 00FB - Scroll right 4 pixels
            0xFB => {
                const width: usize = if (self.isHighRes) 128 else 64;
                const height: usize = if (self.isHighRes) 64 else 32;

                for (0..2) |p| {
                    if ((self.active_planes & (@as(u2, 1) << @intCast(p))) == 0) continue;

                    for (0..height) |coord_y| {
                        const row = coord_y * width;

                        @memmove(
                            self.planes[p][row + 4 .. row + width],
                            self.planes[p][row .. row + width - 4],
                        );

                        @memset(self.planes[p][row .. row + 4], 0);
                    }
                }
            },

            // 00FC - Scroll left 4 pixels
            0xFC => {
                const width: usize = if (self.isHighRes) 128 else 64;
                const height: usize = if (self.isHighRes) 64 else 32;

                for (0..2) |p| {
                    if ((self.active_planes & (@as(u2, 1) << @intCast(p))) == 0) continue;

                    for (0..height) |coord_y| {
                        const row = coord_y * width;

                        @memmove(
                            self.planes[p][row .. row + width - 4],
                            self.planes[p][row + 4 .. row + width],
                        );

                        @memset(self.planes[p][row + width - 4 .. row + width], 0);
                    }
                }
            },

            // 00FD - Exit
            0xFD => {
                self.isRunning = false;
            },

            // 00FE - Disable high-res
            0xFE => {
                self.isHighRes = false;
                @memset(&self.planes[0], 0);
                @memset(&self.planes[1], 0);
            },

            // 00FF - Enable high-res
            0xFF => {
                self.isHighRes = true;
                @memset(&self.planes[0], 0);
                @memset(&self.planes[1], 0);
            },

            else => {
                const width: usize = if (self.isHighRes) 128 else 64;
                const height: usize = if (self.isHighRes) 64 else 32;
                const scroll: usize = n;

                // 00CN - Scroll down N pixels
                if ((opcode & 0x00F0) == 0x00C0) {
                    for (0..2) |p| {
                        if ((self.active_planes & (@as(u2, 1) << @intCast(p))) == 0) continue;

                        if (scroll >= height) {
                            @memset(self.planes[p][0 .. width * height], 0);
                        } else if (scroll != 0) {
                            const offset = scroll * width;
                            const size = (height - scroll) * width;

                            @memmove(
                                self.planes[p][offset .. offset + size],
                                self.planes[p][0..size],
                            );

                            @memset(self.planes[p][0..offset], 0);
                        }
                    }
                }
                // 00DN - Scroll up N pixels
                else if ((opcode & 0x00F0) == 0x00D0) {
                    for (0..2) |p| {
                        if ((self.active_planes & (@as(u2, 1) << @intCast(p))) == 0) continue;

                        if (scroll >= height) {
                            @memset(self.planes[p][0 .. width * height], 0);
                        } else if (scroll != 0) {
                            const offset = scroll * width;
                            const size = (height - scroll) * width;

                            @memmove(
                                self.planes[p][0..size],
                                self.planes[p][offset .. offset + size],
                            );

                            @memset(self.planes[p][size .. size + offset], 0);
                        }
                    }
                }
            },
        },

        // 1NNN - JP addr
        0x1000 => {
            self.pc = nnn;
        },

        // 2NNN - CALL addr
        0x2000 => {
            if (self.sp < self.stack.len) {
                self.stack[self.sp] = self.pc;
                self.sp += 1;
                self.pc = nnn;
            }
        },

        // 3XNN - SE Vx, byte
        0x3000 => {
            if (self.v[x] == nn) skipNextInstruction(self);
        },

        // 4XNN - SNE Vx, byte
        0x4000 => {
            if (self.v[x] != nn) skipNextInstruction(self);
        },

        // 5XYN - SE / Save Range / Load Range
        0x5000 => switch (n) {
            // 5XY0 - SE Vx, Vy
            0x0 => {
                if (self.v[x] == self.v[y]) skipNextInstruction(self);
            },

            // 5XY2 - Save Vx..Vy to [I]
            0x2 => {
                if (x <= y) {
                    var offset: u16 = 0;
                    for (x..y + 1) |reg| {
                        self.memory[self.i +% offset] = self.v[reg];
                        offset += 1;
                    }
                } else {
                    var offset: u16 = 0;
                    var reg: usize = x;
                    while (true) {
                        self.memory[self.i +% offset] = self.v[reg];
                        offset += 1;
                        if (reg == y) break;
                        reg -= 1;
                    }
                }
            },

            // 5XY3 - Load Vx..Vy from [I]
            0x3 => {
                if (x <= y) {
                    var offset: u16 = 0;
                    for (x..y + 1) |reg| {
                        self.v[reg] = self.memory[self.i +% offset];
                        offset += 1;
                    }
                } else {
                    var offset: u16 = 0;
                    var reg: usize = x;
                    while (true) {
                        self.v[reg] = self.memory[self.i +% offset];
                        offset += 1;
                        if (reg == y) break;
                        reg -= 1;
                    }
                }
            },

            else => {},
        },

        // 6XNN - LD Vx, byte
        0x6000 => {
            self.v[x] = nn;
        },

        // 7XNN - ADD Vx, byte
        0x7000 => {
            self.v[x] +%= nn;
        },

        // 8XYN - Arithmetic and logic
        0x8000 => switch (n) {
            // 8XY0 - LD Vx, Vy
            0x0 => {
                self.v[x] = self.v[y];
            },

            // 8XY1 - OR Vx, Vy
            0x1 => {
                self.v[x] |= self.v[y];
            },

            // 8XY2 - AND Vx, Vy
            0x2 => {
                self.v[x] &= self.v[y];
            },

            // 8XY3 - XOR Vx, Vy
            0x3 => {
                self.v[x] ^= self.v[y];
            },

            // 8XY4 - ADD Vx, Vy
            0x4 => {
                const result: u16 = @as(u16, self.v[x]) + self.v[y];
                self.v[0xF] = @intFromBool(result > 0xFF);
                self.v[x] = @truncate(result);
            },

            // 8XY5 - SUB Vx, Vy
            0x5 => {
                const vx = self.v[x];
                const vy = self.v[y];
                self.v[0xF] = @intFromBool(vx >= vy);
                self.v[x] = vx -% vy;
            },

            // 8XY6 - SHR Vx, Vy
            0x6 => {
                const vy = self.v[y];
                self.v[0xF] = vy & 1;
                self.v[x] = vy >> 1;
            },

            // 8XY7 - SUBN Vx, Vy
            0x7 => {
                const vx = self.v[x];
                const vy = self.v[y];
                self.v[0xF] = @intFromBool(vy >= vx);
                self.v[x] = vy -% vx;
            },

            // 8XYE - SHL Vx, Vy
            0xE => {
                const vy = self.v[y];
                self.v[0xF] = (vy >> 7) & 1;
                self.v[x] = vy << 1;
            },

            else => {},
        },

        // 9XY0 - SNE Vx, Vy
        0x9000 => {
            if (n == 0 and self.v[x] != self.v[y]) {
                skipNextInstruction(self);
            }
        },

        // ANNN - LD I, addr
        0xA000 => {
            self.i = nnn;
        },

        // BNNN - JP V0, addr
        0xB000 => {
            self.pc = nnn + self.v[0];
        },

        // CXNN - RND Vx, byte
        0xC000 => {
            self.v[x] = self.rand.int(u8) & nn;
        },

        // DXYN - DRW Vx, Vy, nibble
        0xD000 => {
            const width: usize = if (self.isHighRes) 128 else 64;
            const height: usize = if (self.isHighRes) 64 else 32;

            self.v[0xF] = 0;

            const start_x: usize = @as(usize, self.v[x]) % width;
            const start_y: usize = @as(usize, self.v[y]) % height;
            const bytes_per_sprite: u16 = if (n == 0) 32 else @as(u16, n);
            var sprite_offset: u16 = 0;

            for (0..2) |p| {
                if ((self.active_planes & (@as(u2, 1) << @intCast(p))) == 0) continue;

                if (n == 0) {
                    for (0..16) |row| {
                        const r: u16 = @intCast(row);
                        const byte1 = self.memory[self.i +% sprite_offset +% r * 2];
                        const byte2 = self.memory[self.i +% sprite_offset +% r * 2 +% 1];
                        const sprite_row: u16 = (@as(u16, byte1) << 8) | byte2;

                        for (0..16) |col| {
                            const bit = @as(u16, 1) << @intCast(15 - col);

                            if (sprite_row & bit != 0) {
                                const px = (start_x + col) % width;
                                const py = (start_y + row) % height;
                                const idx = py * width + px;

                                if (self.planes[p][idx] != 0) {
                                    self.v[0xF] = 1;
                                }

                                self.planes[p][idx] ^= 1;
                            }
                        }
                    }
                } else {
                    for (0..@as(usize, n)) |row| {
                        const r: u16 = @intCast(row);
                        const sprite_byte = self.memory[self.i +% sprite_offset +% r];

                        for (0..8) |col| {
                            const bit = @as(u8, 1) << @intCast(7 - col);

                            if (sprite_byte & bit != 0) {
                                const px = (start_x + col) % width;
                                const py = (start_y + row) % height;
                                const idx = py * width + px;

                                if (self.planes[p][idx] != 0) {
                                    self.v[0xF] = 1;
                                }

                                self.planes[p][idx] ^= 1;
                            }
                        }
                    }
                }

                sprite_offset +%= bytes_per_sprite;
            }
        },

        // Ex9E / ExA1
        0xE000 => {
            const key = self.v[x] & 0x0F;
            if (nn == 0x9E) {
                if (self.keys[key]) skipNextInstruction(self);
            } else if (nn == 0xA1) {
                if (!self.keys[key]) skipNextInstruction(self);
            }
        },

        // Fxnn
        0xF000 => {
            // F000 NNNN - LD I, NNNN
            if (opcode == 0xF000) {
                self.i = (@as(u16, self.memory[self.pc]) << 8) | self.memory[self.pc +% 1];
                self.pc +%= 2;
                return;
            }

            switch (nn) {
                // FN01 - PLANE N
                0x01 => {
                    self.active_planes = @truncate(x & 0x03);
                },
                // F002 - AUDIO
                0x02 => {
                    if (x == 0) {
                        for (0..16) |idx| {
                            self.audio_buffer[idx] = self.memory[self.i +% @as(u16, @intCast(idx))];
                        }
                    }
                },
                // Fx07 LD Vx, D
                0x07 => self.v[x] = self.delay_timer,
                // Fx0A LD Vx, K
                0x0A => {
                    var key: ?u8 = null;

                    for (0..16) |k| {
                        if (self.keys[k]) {
                            key = @intCast(k);
                            break;
                        }
                    }

                    if (key) |pressed_key| {
                        self.v[x] = pressed_key;
                    } else {
                        self.pc -%= 2;
                    }
                },
                // Fx15 LD DT, Vx
                0x15 => self.delay_timer = self.v[x],
                // Fx18 LD ST, Vx
                0x18 => self.sound_timer = self.v[x],
                // Fx1E ADD I, Vx
                0x1E => self.i +%= self.v[x],
                // Fx29 LD F, Vx
                0x29 => self.i = (self.v[x] & 0x0F) * 5,
                // Fx30 LD HF, Vx
                0x30 => self.i = 80 + ((self.v[x] & 0x0F) * 10),
                // Fx33 LD B, Vx
                0x33 => {
                    const value = self.v[x];
                    self.memory[self.i] = value / 100;
                    self.memory[self.i +% 1] = (value / 10) % 10;
                    self.memory[self.i +% 2] = value % 10;
                },
                // Fx3A PITCH Vx
                0x3A => {
                    self.pitch = self.v[x];
                },
                // Fx55 LD [I], Vx
                0x55 => {
                    for (0..x + 1) |value| {
                        self.memory[self.i +% @as(u16, @intCast(value))] = self.v[value];
                    }
                    self.i +%= @intCast(x + 1);
                },
                // Fx65 LD Vx, [I]
                0x65 => {
                    for (0..x + 1) |value| {
                        self.v[value] = self.memory[self.i +% @as(u16, @intCast(value))];
                    }
                    self.i +%= @intCast(x + 1);
                },
                // Fx75 LD R, Vx
                0x75 => {
                    for (0..x + 1) |value| {
                        self.rpl[value] = self.v[value];
                    }
                },
                // Fx85 LD Vx, R
                0x85 => {
                    for (0..x + 1) |value| {
                        self.v[value] = self.rpl[value];
                    }
                },
                else => {
                    std.debug.print("Unknown opcode: 0x{X:0>4} at PC: 0x{X:0>4}\n", .{ opcode, self.pc -% 2 });
                },
            }
        },

        else => {
            std.debug.print("Unknown opcode: 0x{X:0>4} at PC: 0x{X:0>4}\n", .{ opcode, self.pc -% 2 });
        },
    }
}
