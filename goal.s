format ELF64

public start as '_start'

section '.text' executable
start:
	add ax, 0x42
	mov rax, 0x3c
	mov rdi, 0
	syscall
	
