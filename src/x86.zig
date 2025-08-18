const std = @import("std");
// http://wiki.osdev.org/X86-64_Instruction_Encoding
pub const Instruction = struct {
    const DataType = union(enum) {
        byte: i8,
        word: i16,
        dword: i32,
        qword: i64,
        fn length(self: DataType) u4 {
            return switch (self) {
                inline else => |_, tag| @sizeOf(@FieldType(DataType, @tagName(tag))),
            };
        }

        fn serialize(self: DataType, W: type, stream: W) !void {
            const data_ptr: [*]const u8 = @ptrCast(&self);
            _ = try stream.write(data_ptr[0..self.length()]);
        }
    };

    // http://wiki.osdev.org/X86-64_Instruction_Encoding#Legacy_Prefixes
    const Prefix = union(enum) {
        const REX = packed struct(u8) {
            b: u1 = 0,
            x: u1 = 0,
            r: u1 = 0,
            w: u1 = 0,
            fbp: u4 = 0b0100,
        };
        const VEX_XOP = union(enum) { // TODO
            two_byte: packed struct(u16) { b0: u8 = 0xC5, b1: packed struct(u8) { pp: u2, L: u1, vvvv: u4, R: u1 } },
            three_byte: packed struct(u24) { b0: u8 = 0xC4, b1: packed struct(u8) {
                m_mmmm: u5,
                B: u1,
                X: u1,
                R: u1,
            }, b2: packed struct(u8) { pp: u2, L: u1, vvvv: u4, W: u1 } },
        };
        rex: REX,
        vex_xop: VEX_XOP,
        legacy: enum(u8) {
            // When there are two or more prefixes from a single group, the behavior is undefined.
            // Some processors ignore the subsequent prefixes from the same group, or use only
            // the last prefix specified for any group.
            // GROUP 1:
            // Legal Instructions are:
            // ADC, ADD, AND, BTC, BTR, BTS, CMPXCHG, CMPXCHG8B, CMPXCHG16B, DEC, INC, NEG, NOT, OR, SBB, SUB, XADD, XCHG and XOR.
            LOCK = 0xF0,
            // REPNE/REPNZ:
            // CMPS, CMPSB, CMPSD, CMPSW, SCAS, SCASB, SCASD and SCASW
            REPNE_REPNZ = 0xF2,
            // REP:
            // INS, LODS, MOVS, OUTS and STOS
            // REPE/REPZ:
            // CMPS, CMPSB, CMPSD, CMPSW, SCAS, SCASB, SCASD and SCASW
            REP_REPE_REPZ = 0xF3,
            // GROUP 3:
            OP_SZ_OR = 0x66,
            // GROUP 4:
            ADDR_SZ_OR = 0x67,
            // GROUP 2:
            // In 64-bit the CS, SS, DS and ES segment overrides are ignored
            CS_SEG_OR = 0x2E,
            SS_SEG_OR = 0x36,
            DS_SEG_OR = 0x3E,
            ES_SEG_OR = 0x26,
            FS_SEG_OR = 0x64,
            GS_SEG_OR = 0x65,
            // microarch behavior varies refer to
            // Intel 64 and IA-32 Architectures Optimization Reference Manual
            pub const BR_TAKEN = 0x3E; // used only with Jcc instructions
            pub const BR_NOT_TAKEN = 0x2E; // .. ^
        },

        fn length(self: Prefix) u4 {
            return switch (self) {
                inline else => |_, tag| @sizeOf(@FieldType(Prefix, @tagName(tag))),
            };
        }

        fn serialize(self: Prefix, W: type, stream: W) !void {
            const data_ptr: [*]const u8 = @ptrCast(&self);
            _ = try stream.write(data_ptr[0..self.length()]);
        }
    };
    prefix: ?[]Prefix = null, // TODO prefix can be both legacy and REX. Figure 2-3. Prefix Ordering in 64-bit mode
    opcode: []const u8,
    mod: ?packed struct(u8) {
        rm: u3,
        reg_opcode: u3 = 0b000,
        mod: u2,
    } = null,
    sib: ?packed struct(u8) {
        base: u3,
        index: u3,
        scale: u2,
    } = null,
    displacement: ?DataType = null, // TODO: Constraints are not properly enforced
    immediate: ?DataType = null,

    const Self = @This();
    pub fn serialize(self: Self, W: type, w: W) !void {
        if (self.prefix) |pfx| {
            for (pfx) |p| try p.serialize(W, w);
        }
        _ = try w.write(self.opcode);
        if (self.mod) |m| _ = try w.write(std.mem.asBytes(&m));
        if (self.sib) |s| _ = try w.write(std.mem.asBytes(&s));
        if (self.displacement) |d| try d.serialize(W, w);
        if (self.immediate) |i| try i.serialize(W, w);
    }

    pub fn length(self: Self) u4 {
        var sum: u4 = 0;
        if (self.prefix) |_| sum += 1;
        sum += @intCast(self.opcode.len);
        if (self.mod) |_| sum += 1;
        if (self.sib) |_| sum += 1;
        if (self.displacement) |d| sum += d.length();
        if (self.immediate) |i| sum += i.length();
        return sum;
    }

    pub fn new(template: Self, operand: DataType) Self {
        var inst = template;
        inst.immediate = operand;
        return inst;
    }

    pub fn new_reg(template: Self, operand: DataType, reg: Register) Self {
        var inst = template;
        inst.immediate = operand;
        switch (reg) {
            .ax => inst.mod = .{ .mod = 0b11, .rm = 0b000 },
            .di => inst.mod = .{ .mod = 0b11, .rm = 0b111 },
            .si => inst.mod = .{ .mod = 0b00, .rm = 0b110 },
            else => std.debug.panic("unimplemented", .{}),
        }
        return inst;
    }
};

pub const Register = enum { ax, cx, dx, bx, si, di, sp, bp, r0, r1, r2, r3, r4, r5, r6, r7, r8, r9, r10, r11, r12, r13, r14, r15 };

// https://www.felixcloutier.com/x86/add
pub const ADD_AL_IMM8 = Instruction{
    .opcode = &[_]u8{0x04},
    .immediate = .{ .byte = 0 },
};
pub const ADD_AX_IMM16 = Instruction{
    .opcode = &[_]u8{0x05},
    .immediate = .{ .word = 0 },
};
pub const ADD_EAX_IMM32 = Instruction{
    .opcode = &[_]u8{0x05},
    .immediate = .{ .double = 0 },
};
pub const ADD_RAX_SEIMM32 = Instruction{
    .prefix = &[_]Instruction.Prefix{.{ .rex = .{ .w = 1 } }},
    .opcode = &[_]u8{0x05},
    .immediate = .{ .double = 0 },
};

pub const ADD_RM8_IMM8 = Instruction{
    .opcode = &[_]u8{0x80},
    .immediate = .{ .byte = 0 },
};

pub const ADD_RM8_SEIMM8 = Instruction{
    .opcode = &[_]u8{0x80},
    .immediate = .{ .byte = 0 },
};

pub const ADD_RM8_RM8 = Instruction{
    .opcode = &[_]u8{0x00},
};

pub const MOV_RM64_IMM64 = Instruction{
    .prefix = @constCast(&[_]Instruction.Prefix{.{ .rex = .{ .w = 1 } }}),

    .opcode = &[_]u8{0xC7},
    .immediate = .{ .dword = 0 },
};

pub const SYSCALL = Instruction{
    .opcode = &[_]u8{ 0x0F, 0x05 }, // syscall
};
