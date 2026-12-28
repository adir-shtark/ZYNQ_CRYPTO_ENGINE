_STACK_SIZE = DEFINED(_STACK_SIZE) ? _STACK_SIZE : 0x2000;
_HEAP_SIZE = DEFINED(_HEAP_SIZE) ? _HEAP_SIZE : 0x2000;
_IRQ_STACK_SIZE = DEFINED(_IRQ_STACK_SIZE) ? _IRQ_STACK_SIZE : 1024;
_ABORT_STACK_SIZE = DEFINED(_ABORT_STACK_SIZE) ? _ABORT_STACK_SIZE : 1024;
_SUPERVISOR_STACK_SIZE = DEFINED(_SUPERVISOR_STACK_SIZE) ? _SUPERVISOR_STACK_SIZE : 2048;
_FIQ_STACK_SIZE = DEFINED(_FIQ_STACK_SIZE) ? _FIQ_STACK_SIZE : 1024;
_UNDEF_STACK_SIZE = DEFINED(_UNDEF_STACK_SIZE) ? _UNDEF_STACK_SIZE : 1024;

MEMORY
{
   ps7_ddr_0 : ORIGIN = 0x00100000, LENGTH = 0x1FF00000
}

ENTRY(_vector_table)

SECTIONS
{
.text : {
   KEEP (*(.vectors))
   *(.boot)
   *(.text)
   *(.text.*)
   *(.gnu.linkonce.t.*)
   *(.plt)
   *(.gnu_warning)
   *(.gcc_except_table)
   *(.glue_7)
   *(.glue_7t)
   *(.vfp11_veneer)
   *(.ARM.extab)
   *(.gnu.linkonce.armextab.*)
} > ps7_ddr_0

.init : {
   _init = .;
   KEEP (*(.init))
} > ps7_ddr_0

.fini : {
   _fini = .;
   KEEP (*(.fini))
} > ps7_ddr_0

.rodata : {
   __rodata_start = .;
   *(.rodata)
   *(.rodata.*)
   *(.gnu.linkonce.r.*)
   __rodata_end = .;
} > ps7_ddr_0

.data : {
   __data_start = .;
   *(.data)
   *(.data.*)
   *(.gnu.linkonce.d.*)
   *(.jcr)
   *(.got)
   *(.got.plt)
   __data_end = .;
} > ps7_ddr_0

.sbss (NOLOAD) : {
   __sbss_start = .;
   *(.sbss)
   *(.sbss.*)
   *(.gnu.linkonce.sb.*)
   __sbss_end = .;
} > ps7_ddr_0

.bss (NOLOAD) : {
   __bss_start = .;
   __bss_start__ = .;
   *(.bss)
   *(.bss.*)
   *(.gnu.linkonce.b.*)
   *(COMMON)
   __bss_end = .;
   __bss_end__ = .;
} > ps7_ddr_0

.heap (NOLOAD) : {
   . = ALIGN(8);
   _heap = .;
   . += _HEAP_SIZE;
   _heap_end = .;
} > ps7_ddr_0

.stack (NOLOAD) : {
   . = ALIGN(8);
   _stack_end = .;
   . += _STACK_SIZE;
   . = ALIGN(8);
   __stack = .;
   _stack = .;
   . += _IRQ_STACK_SIZE;
   . = ALIGN(8);
   __irq_stack = .;
   . += _SUPERVISOR_STACK_SIZE;
   . = ALIGN(8);
   __supervisor_stack = .;
   . += _ABORT_STACK_SIZE;
   . = ALIGN(8);
   __abort_stack = .;
   . += _FIQ_STACK_SIZE;
   . = ALIGN(8);
   __fiq_stack = .;
   . += _UNDEF_STACK_SIZE;
   . = ALIGN(8);
   __undef_stack = .;
} > ps7_ddr_0

_end = .;
}
