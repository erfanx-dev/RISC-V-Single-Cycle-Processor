addi x1, x0, 19

outer:
    addi x2, x0, 0
    add  x3, x1, x0

inner:
    lw   x4, 0(x2)
    lw   x5, 4(x2)
    slt  x6, x5, x4
    beq  x6, x0, no_swap
    sw   x5, 0(x2)
    sw   x4, 4(x2)

no_swap:
    addi x2, x2, 4
    addi x3, x3, -1
    bne  x3, x0, inner
    addi x1, x1, -1
    bne  x1, x0, outer

end:
    jal  x0, end