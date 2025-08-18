const std = @import("std");
const x86 = @import("x86.zig");
const elf = @import("elf.zig");

pub fn main() !u8 {
    const add = x86.ADD_AL_IMM8.new(.{ .byte = 42 });
    const mov_rax = x86.MOV_RM64_IMM64.new_reg(.{ .dword = 0x3c }, .ax);
    const mov_rdi = x86.MOV_RM64_IMM64.new_reg(.{ .dword = 0x11 }, .di);

    try elf.write_program("foo.o", &[_]x86.Instruction{
        add,
        mov_rax,
        mov_rdi,
        x86.SYSCALL,
    });
    return 0;
}
