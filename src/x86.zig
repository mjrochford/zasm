const std = @import ("std");
pub const Instruction = struct {
    const DataType = union(enum) {
        byte: i8,
        word: i16,
        dword: i32,
        qword: i64,
        fn length(self: DataType) u32 {
            return switch (self) {
                .byte => 1,
                .word => 2,
                .dword => 4,
                .qword => 8,
            };
        }

        fn serialize(self: DataType, W: type, stream: W) !void {
            switch (self) {
                .byte => |b| _ = try stream.writeByte(@bitCast(b)),
                .word => |w| _ = try stream.write(std.mem.asBytes(&w)),
                .dword => |d| _ = try stream.write(std.mem.asBytes(&d)),
                .qword => |q| _ = try stream.write(std.mem.asBytes(&q)),
            }
        }
    };
    prefix: ?u8 = null, // TODO prefix can be both legacy and REX. Figure 2-3. Prefix Ordering in 64-bit mode
    opcode: []const u8,
    mod: ?packed struct(u8) {
        rm: u3,
        reg_opcode: u3,
        mod: u2,
    } = null,
    sib: ?packed struct(u8) {
        base: u3,
        index: u3,
        scale: u2,
    } = null,
    displacement: ?DataType = null, // Constraints are not properly enforced
    immediate: ?DataType = null,

    const Self = @This();
    pub fn serialize(self: Self, W: type, w: W) !void {
        if (self.prefix) |pfx| _ = try w.writeByte(pfx);
        _ = try w.write(self.opcode);
        if (self.mod) |m| _ = try w.write(std.mem.asBytes(&m));
        if (self.sib) |s| _ = try w.write(std.mem.asBytes(&s));
        if (self.displacement) |d| try d.serialize(W, w);
        if (self.immediate) |i| try i.serialize(W, w);
    }

    pub fn length(self: Self) u32 {
        var sum: u32 = 0;
        if (self.prefix) |_| sum += 1;
        sum += @intCast(self.opcode.len);
        if (self.mod) |_| sum += 1;
        if (self.sib) |_| sum += 1;
        if (self.displacement) |d| sum += d.length();
        if (self.immediate) |i| sum += i.length();
        return sum;
    }
};

pub const REX = packed struct(u8) {
    b: u1 = 0,
    x: u1 = 0,
    r: u1 = 0,
    w: u1 = 0,
    fbp: u4 = 0b0100,
};

// https://www.felixcloutier.com/x86/add
pub const ADD_AL_IMM8 = Instruction{
    .opcode = &[_]u8{0x04},
    .immediate = .{ .byte = 0 },
};
const ADD_AX_IMM16 = Instruction{
    .opcode = &[_]u8{0x05},
    .immediate = .{ .word = 0 },
};
const ADD_EAX_IMM32 = Instruction{
    .opcode = &[_]u8{0x05},
    .immediate = .{ .double = 0 },
};
const ADD_RAX_SEIMM32 = Instruction{
    // .prefix = 0b01001000, // REX. W
    .prefix = REX{ .w = 1 }, // REX. W
    .opcode = &[_]u8{0x05},
    .immediate = .{ .double = 0 },
};

const ADD_RM8_IMM8 = Instruction{
    .opcode = &[_]u8{0x80},
    .immediate = .{ .byte = 0 },
};

const ADD_RM8_SEIMM8 = Instruction{
    .prefix = REX{},
    .opcode = &[_]u8{0x80},
    .immediate = .{ .byte = 0 },
};

const ADD_RM8_RM8 = Instruction{
    .prefix = REX{},
    .opcode = &[_]u8{0x00},
};
