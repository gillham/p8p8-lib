/* The Sega Genesis / Mega Drive, a cartridge without extra chips (the genesis target
   of p8p8): the code and what has values are in the ROM from address 0; variables
   are in the machine's 64 KB of RAM, and those with values have them in the ROM,
   from where the startup code copies them.

   The variables are in the RAM's upper half, written as the last 32 KB of the address
   space ($ffff8000; the 68000 has 24 address lines, so that is $ff8000): there an
   address of 16 bits reaches them, which is what the compiler writes when a program's
   variables fit (28 KB with the stack's 4 KB taken off; link_far.ld otherwise).  The
   RAM's lower half ($ff0000 to $ff7fff) is the program's to use by address. */
MEMORY {
  rom : org = 0x000000, len = 0x400000
  ram : org = 0xffff8000, len = 0x007000
}
SECTIONS {
  .text : { *(.header) *(.text) . = ALIGN(2); } > rom
  .data : { p8_data_start = .; *(.data) . = ALIGN(2); } > ram AT> rom
  .bss (NOLOAD) : { prog8_bss_section_start = .; *(.bss) *(COMMON) . = ALIGN(2); prog8_program_end = .; } > ram
  p8_data_rom = LOADADDR(.data);
  p8_data_size = SIZEOF(.data);
}
