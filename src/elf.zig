const std = @import("std");
const x86 = @import("x86.zig");
const elf_c = @cImport(
    @cInclude("elf.h"),
);

const HeaderTable = struct {};

pub fn write_program(path: []const u8, program: []const x86.Instruction) !void {
    const aout = try std.fs.cwd().createFile(path, .{});

    const p_hdr_table = &[_]elf_c.Elf64_Phdr{
        // .{
        //     .p_type = elf_c.PT_LOAD,
        //     .p_flags = 0,
        //     .p_offset = @sizeOf(elf_c.Elf64_Ehdr),
        //     .p_vaddr = 0,
        //     .p_paddr = 0,
        //     .p_filesz = 0,
        //     .p_memsz = 0,
        //     .p_align = 0,
        // },
    };

    const sym_str_tab = "\x00" ++
        "progbits\x00" ++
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
    const text_sec_sym_name_idx = std.mem.indexOf(u8, sym_str_tab, "progbits");
    const start_name_idx = std.mem.indexOf(u8, sym_str_tab, "_start");
    const sym_tab = [_]elf_c.Elf64_Sym{
        .{},
        .{
            .st_name = @intCast(text_sec_sym_name_idx.?),
            .st_info = elf_c.STT_SECTION,
            .st_other = elf_c.STV_DEFAULT,
            .st_shndx = 4, // .text
            .st_value = 0,
            .st_size = 0,
        },
        .{
            .st_name = @intCast(start_name_idx.?),
            .st_info = (elf_c.STT_FUNC & 0xf) + (elf_c.STB_GLOBAL << 4),
            .st_other = elf_c.STV_DEFAULT,
            .st_shndx = 4, // .text
            .st_value = 0,
            .st_size = 0,
        },
    };

    // $ man 5 elf
    // ...
    //    The initial entry is used in ELF extensions for e_phnum, e_shnum, and  e_shstrndx;
    //    in  other cases,  each  field in the initial entry is set to zero.  An object file
    //    does not have sections for these special indices
    // ...
    var s_hdr_table: [5]elf_c.Elf64_Shdr = undefined;
    @memset(&s_hdr_table, .{});
    // .shstrtab
    s_hdr_table[1] = .{
        .sh_name = @intCast(sh_str_tab_name_idx.?),
        .sh_type = elf_c.SHT_STRTAB,
        .sh_flags = 0,
        .sh_addr = 0,
        .sh_offset = @sizeOf(elf_c.Elf64_Ehdr) + p_hdr_table.len * @sizeOf(elf_c.Elf64_Phdr) + s_hdr_table.len * @sizeOf(elf_c.Elf64_Shdr),
        .sh_size = sh_str_tab_sz,
        .sh_link = 0,
        .sh_info = 0,
        .sh_addralign = 0,
        .sh_entsize = 0,
    };

    // .strtab
    s_hdr_table[2] = .{
        .sh_name = @intCast(str_tab_name_idx.?),
        .sh_type = elf_c.SHT_STRTAB,
        .sh_flags = 0,
        .sh_addr = 0,
        .sh_offset = @sizeOf(elf_c.Elf64_Ehdr) + p_hdr_table.len * @sizeOf(elf_c.Elf64_Phdr) + s_hdr_table.len * @sizeOf(elf_c.Elf64_Shdr) + sh_str_tab_sz,
        .sh_size = sym_str_tab_sz,
        .sh_link = 0,
        .sh_info = 0,
        .sh_addralign = 0,
        .sh_entsize = 0,
    };

    // .symtab
    s_hdr_table[3] = .{
        .sh_name = @intCast(sym_tab_name_idx.?),
        .sh_type = elf_c.SHT_SYMTAB,
        .sh_flags = 0,
        .sh_addr = 0,
        .sh_offset = @sizeOf(elf_c.Elf64_Ehdr) + p_hdr_table.len * @sizeOf(elf_c.Elf64_Phdr) + s_hdr_table.len * @sizeOf(elf_c.Elf64_Shdr) + sh_str_tab_sz + sym_str_tab_sz,
        .sh_size = sym_tab.len * @sizeOf(elf_c.Elf64_Sym),
        .sh_link = 2, // reference sym_str_tab
        .sh_info = 2,
        .sh_addralign = 0,
        .sh_entsize = @sizeOf(elf_c.Elf64_Sym),
    };

    const prog_start = @sizeOf(elf_c.Elf64_Ehdr) + p_hdr_table.len * @sizeOf(elf_c.Elf64_Phdr) + s_hdr_table.len * @sizeOf(elf_c.Elf64_Shdr) + sh_str_tab_sz + sym_str_tab_sz + sym_tab.len * @sizeOf(elf_c.Elf64_Sym);
    var prog_sz: u32 = 0;
    for (program) |inst| {
        prog_sz += inst.length();
    }

    // .text
    s_hdr_table[4] = .{
        .sh_name = @intCast(text_name_idx.?),
        .sh_type = elf_c.SHT_PROGBITS,
        .sh_flags = elf_c.SHF_EXECINSTR | elf_c.SHF_ALLOC,
        .sh_addr = 0,
        .sh_offset = prog_start,
        .sh_size = prog_sz,
        .sh_link = 0,
        .sh_info = 0,
        .sh_addralign = 0,
        .sh_entsize = 0,
    };

    const e_hdr = elf_c.Elf64_Ehdr{
        .e_ident = .{ elf_c.ELFMAG0, elf_c.ELFMAG1, elf_c.ELFMAG2, elf_c.ELFMAG3, elf_c.ELFCLASS64, elf_c.ELFDATA2LSB, elf_c.EV_CURRENT, elf_c.ELFOSABI_SYSV, 0, 0, 0, 0, 0, 0, 0, 0 },
        .e_type = elf_c.ET_REL,
        .e_machine = elf_c.EM_X86_64,
        .e_entry = prog_start,
        .e_phoff = if (p_hdr_table.len > 0) @sizeOf(elf_c.Elf64_Ehdr) else 0,
        .e_shoff = @sizeOf(elf_c.Elf64_Ehdr) + p_hdr_table.len * @sizeOf(elf_c.Elf64_Phdr),
        .e_flags = 0,
        .e_ehsize = @sizeOf(elf_c.Elf64_Ehdr),
        .e_phentsize = if (p_hdr_table.len > 0) @sizeOf(elf_c.Elf64_Phdr) else 0,
        .e_phnum = p_hdr_table.len,
        .e_shentsize = @sizeOf(elf_c.Elf64_Shdr),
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
