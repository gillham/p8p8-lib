/* The Sega Genesis / Mega Drive, a cartridge without extra chips (the genesis target
   of p8p8): the code and what has values are in the ROM from address 0; variables
   are in the machine's 64 KB of RAM, and those with values have them in the ROM,
   from where the startup code copies them.

   This is the layout for a program with many variables: all of the RAM but the
   stack's 4 KB (link.ld is the usual one). */
MEMORY {
  rom : org = 0x000000, len = 0x400000
  ram : org = 0xff0000, len = 0x00f000
}
SECTIONS {
  .text : { *(.header) *(.text) . = ALIGN(2); } > rom
  .data : { p8_data_start = .; *(.data) . = ALIGN(2); } > ram AT> rom
  .bss (NOLOAD) : { prog8_bss_section_start = .; *(.bss) *(COMMON) . = ALIGN(2); prog8_program_end = .; } > ram
  p8_data_rom = LOADADDR(.data);
  p8_data_size = SIZEOF(.data);
}
