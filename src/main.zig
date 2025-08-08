const std = @import("std");
const elf = @cImport(
    @cInclude("elf.h"),
);
const x86 = @import ("x86.zig");

pub fn write_program(path: []const u8, program: []const x86.Instruction) !void {
    const aout = try std.fs.cwd().createFile(path, .{} );

    const p_hdr_table = &[_]elf.Elf64_Phdr{
        // .{
        //     .p_type = elf.PT_LOAD,
        //     .p_flags = 0,
        //     .p_offset = @sizeOf(elf.Elf64_Ehdr),
        //     .p_vaddr = 0,
        //     .p_paddr = 0,
        //     .p_filesz = 0,
        //     .p_memsz = 0,
        //     .p_align = 0,
        // },
    };

    const sym_str_tab = "\x00" ++
        ".text\x00" ++
        "_start\x00" ++
        "\x00";
    const sh_str_tab = "\x00" ++
        ".text\x00" ++
        ".shstrtab\x00" ++
        ".strtab\x00" ++
        ".symtab\x00" ++
        "\x00";
    const sh_str_tab_sz: u32 = @intCast(sh_str_tab.len);
    const sh_str_tab_name_idx = std.mem.indexOf(u8, sh_str_tab, ".shstrtab");
    const str_tab_name_idx = std.mem.indexOf(u8, sh_str_tab, ".strtab");
    const sym_tab_name_idx = std.mem.indexOf(u8, sh_str_tab, ".symtab");
    const text_name_idx = std.mem.indexOf(u8, sh_str_tab, ".text");

    const sym_str_tab_sz: u32 = @intCast(sym_str_tab.len);
    const start_name_idx = std.mem.indexOf(u8, sym_str_tab, "_start");

    // $ man 5 elf
    // ...
    //    The initial entry is used in ELF extensions for e_phnum, e_shnum, and  e_shstrndx;
    //    in  other cases,  each  field in the initial entry is set to zero.  An object file
    //    does not have sections for these special indices
    // ...
    var s_hdr_table: [5]elf.Elf64_Shdr = undefined;
    @memset(&s_hdr_table, .{});
    // .shstrtab
    s_hdr_table[1] = .{
        .sh_name = @intCast(sh_str_tab_name_idx.?),
        .sh_type = elf.SHT_STRTAB,
        .sh_flags = 0,
        .sh_addr = 0,
        .sh_offset = @sizeOf(elf.Elf64_Ehdr) + p_hdr_table.len * @sizeOf(elf.Elf64_Phdr) + s_hdr_table.len * @sizeOf(elf.Elf64_Shdr),
        .sh_size = sh_str_tab_sz,
        .sh_link = 0,
        .sh_info = 0,
        .sh_addralign = 0,
        .sh_entsize = 0,
    };

    // .strtab
    s_hdr_table[2] = .{
        .sh_name = @intCast(str_tab_name_idx.?),
        .sh_type = elf.SHT_STRTAB,
        .sh_flags = 0,
        .sh_addr = 0,
        .sh_offset = @sizeOf(elf.Elf64_Ehdr) + p_hdr_table.len * @sizeOf(elf.Elf64_Phdr) + s_hdr_table.len * @sizeOf(elf.Elf64_Shdr) + sh_str_tab_sz,
        .sh_size = sym_str_tab_sz,
        .sh_link = 0,
        .sh_info = 0,
        .sh_addralign = 0,
        .sh_entsize = 0,
    };

    const sym_tab = [_]elf.Elf64_Sym{
        .{},
        .{
            .st_name = @intCast(text_name_idx.?),
            .st_info = elf.STT_SECTION,
            .st_other = elf.STV_DEFAULT,
            .st_shndx = 4, // .text
            .st_value = 0,
            .st_size = 0,
        },
        .{
            .st_name = @intCast(start_name_idx.?),
            .st_info = (elf.STT_FUNC & 0xf) + (elf.STB_GLOBAL << 4),
            .st_other = elf.STV_DEFAULT,
            .st_shndx = 4, // .text
            .st_value = 0,
            .st_size = 0,
        },
    };

    // .symtab
    s_hdr_table[3] = .{
        .sh_name = @intCast(sym_tab_name_idx.?),
        .sh_type = elf.SHT_SYMTAB,
        .sh_flags = 0,
        .sh_addr = 0,
        .sh_offset = @sizeOf(elf.Elf64_Ehdr) + p_hdr_table.len * @sizeOf(elf.Elf64_Phdr) + s_hdr_table.len * @sizeOf(elf.Elf64_Shdr) + sh_str_tab_sz + sym_str_tab_sz,
        .sh_size = sym_tab.len * @sizeOf(elf.Elf64_Sym),
        .sh_link = 2, // reference sym_str_tab
        .sh_info = 2,
        .sh_addralign = 0,
        .sh_entsize = @sizeOf(elf.Elf64_Sym),
    };

    const prog_start = @sizeOf(elf.Elf64_Ehdr) + p_hdr_table.len * @sizeOf(elf.Elf64_Phdr) + s_hdr_table.len * @sizeOf(elf.Elf64_Shdr) + sh_str_tab_sz + sym_str_tab_sz + sym_tab.len * @sizeOf(elf.Elf64_Sym);
    var prog_sz: u32 = 0;
    for (program) |inst| {
        prog_sz += inst.length();
    }

    // .text
    s_hdr_table[4] = .{
        .sh_name = @intCast(text_name_idx.?),
        .sh_type = elf.SHT_PROGBITS,
        .sh_flags = elf.SHF_EXECINSTR | elf.SHF_ALLOC,
        .sh_addr = 0,
        .sh_offset = prog_start,
        .sh_size = prog_sz,
        .sh_link = 0,
        .sh_info = 0,
        .sh_addralign = 0,
        .sh_entsize = 0,
    };

    const e_hdr = elf.Elf64_Ehdr{
        .e_ident = .{
            elf.ELFMAG0,
            elf.ELFMAG1,
            elf.ELFMAG2,
            elf.ELFMAG3,
            elf.ELFCLASS64,
            elf.ELFDATA2LSB,
            elf.EV_CURRENT,
            elf.ELFOSABI_SYSV,
            0, 0, 0, 0, 0, 0, 0, 0
        },
        .e_type = elf.ET_REL,
        .e_machine = elf.EM_X86_64,
        .e_entry = prog_start,
        .e_phoff = if (p_hdr_table.len > 0) @sizeOf(elf.Elf64_Ehdr) else 0,
        .e_shoff = @sizeOf(elf.Elf64_Ehdr) + p_hdr_table.len * @sizeOf(elf.Elf64_Phdr),
        .e_flags = 0,
        .e_ehsize = @sizeOf(elf.Elf64_Ehdr),
        .e_phentsize = if (p_hdr_table.len > 0) @sizeOf(elf.Elf64_Phdr) else 0,
        .e_phnum = p_hdr_table.len,
        .e_shentsize = @sizeOf(elf.Elf64_Shdr),
        .e_shnum = s_hdr_table.len,
        .e_shstrndx = 1,
    };

    _ = try aout.write(std.mem.asBytes(&e_hdr));
    if (p_hdr_table.len > 0) _ = try aout.write(std.mem.asBytes(&p_hdr_table));
    _ = try aout.write(std.mem.asBytes(&s_hdr_table));
    _ = try aout.write(sh_str_tab);
    _ = try aout.write(sym_str_tab);
    _ = try aout.write(std.mem.asBytes(&sym_tab));

    const w = aout.writer();
    for (program) |inst| {
        try inst.serialize(std.fs.File.Writer, w);
    }
}

pub fn main() !u8 {
    var i = x86.ADD_AL_IMM8;
    i.immediate.?.byte = 42;
    try write_program("foo.o", &[_]x86.Instruction{
        i,
        .{
            .prefix = @bitCast(x86.REX{.w = 1}),
            .opcode = &[_]u8{ 0xC7 },
            .mod = .{
                .mod = 0b11,
                .reg_opcode = 0b000,
                .rm = 0b000, // RAX
            },
            .immediate = .{ .dword = 0x3c }, // exit
        },
        .{
            .prefix = @bitCast(x86.REX{.w = 1}),
            .opcode = &[_]u8{ 0xC7 },
            .mod = .{
                .mod = 0b11,
                .reg_opcode = 0b000,
                .rm = 0b111, // RDI
            },
            .immediate = .{ .dword = 115 },
        },
        .{
            .opcode = &[_]u8{ 0x0F, 0x05 }, // syscall
        },
    });
    return 0;
}
