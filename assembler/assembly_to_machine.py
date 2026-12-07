import sys
import re
from pathlib import Path


R_TYPE = {
    'add': (0, 0), 'sub': (0, 0x20),
    'and': (7, 0), 'or': (6, 0), 'slt': (2, 0)
}

I_TYPE = {'addi': 0, 'xori': 4, 'ori': 6, 'slti': 2}
B_TYPE = {'beq': 0, 'bne': 1}


def reg(text):
    if not re.fullmatch(r'x(?:[0-9]|[12][0-9]|3[01])', text):
        raise ValueError(f'Invalid register: {text}')
    return int(text[1:])


def number(text):
    return int(text, 0) if text.lower().lstrip('+-').startswith(('0x', '0b', '0o')) else int(text)


def signed_imm(value, bits):
    if not -(1 << (bits - 1)) <= value < (1 << (bits - 1)):
        raise ValueError(f'Immediate {value} does not fit in {bits} signed bits')
    return value & ((1 << bits) - 1)


def i_type(opcode, f3, rd, rs1, imm):
    imm = signed_imm(imm, 12)
    return (imm << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | opcode


def offset(target, pc, labels, bits):
    value = labels[target] - pc if target in labels else number(target)
    if value % 2:
        raise ValueError('Branch/jump offset must be even')
    return signed_imm(value, bits)


def encode(line, pc, labels):
    op, *args = re.split(r'[\s,()]+', line.strip().lower().rstrip(')'))

    if op in R_TYPE:
        rd, rs1, rs2 = map(reg, args)
        f3, f7 = R_TYPE[op]
        return (f7 << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | 0x33

    if op in I_TYPE:
        rd, rs1, imm = args
        return i_type(0x13, I_TYPE[op], reg(rd), reg(rs1), number(imm))

    if op in ('lw', 'jalr'):
        rd, imm, rs1 = args
        opcode, f3 = (0x03, 2) if op == 'lw' else (0x67, 0)
        return i_type(opcode, f3, reg(rd), reg(rs1), number(imm))

    if op == 'sw':
        rs2, imm, rs1 = args
        imm = signed_imm(number(imm), 12)
        return ((imm >> 5) << 25) | (reg(rs2) << 20) | (reg(rs1) << 15) | (2 << 12) | ((imm & 31) << 7) | 0x23

    if op in B_TYPE:
        rs1, rs2, target = args
        imm = offset(target, pc, labels, 13)
        return (((imm >> 12) & 1) << 31) | (((imm >> 5) & 63) << 25) | (reg(rs2) << 20) | (reg(rs1) << 15) | (B_TYPE[op] << 12) | (((imm >> 1) & 15) << 8) | (((imm >> 11) & 1) << 7) | 0x63

    if op == 'lui':
        rd, imm = args
        imm = number(imm)
        if not -(1 << 19) <= imm < (1 << 20):
            raise ValueError('LUI immediate must fit in 20 bits')
        return ((imm & 0xFFFFF) << 12) | (reg(rd) << 7) | 0x37

    if op == 'jal':
        rd, target = args
        imm = offset(target, pc, labels, 21)
        return (((imm >> 20) & 1) << 31) | (((imm >> 1) & 1023) << 21) | (((imm >> 11) & 1) << 20) | (((imm >> 12) & 255) << 12) | (reg(rd) << 7) | 0x6F

    raise ValueError(f'Unsupported instruction: {op}')


def assemble(source):
    labels = {}
    instructions = []
    pc = 0

    # Pass 1: find label addresses.
    for line_no, line in enumerate(source.splitlines(), 1):
        line = re.split(r'#|//|;', line, maxsplit=1)[0].strip().lower()
        if not line:
            continue

        while ':' in line:
            label, line = (part.strip() for part in line.split(':', 1))
            if not re.fullmatch(r'[a-z_][a-z0-9_]*', label) or label in labels:
                raise ValueError(f'Line {line_no}: Invalid or duplicate label: {label}')
            labels[label] = pc

        if line:
            instructions.append((line_no, pc, line))
            pc += 4

    # Pass 2: encode instructions using those addresses.
    words = []
    for line_no, pc, line in instructions:
        try:
            words.append(encode(line, pc, labels))
        except ValueError as error:
            raise ValueError(f'Line {line_no}: {error} ({line})') from None
    return words


if __name__ == '__main__':
    if len(sys.argv) not in (2, 3):
        sys.exit('Usage: python3 assembler.py program.asm [inst.mem]')

    output = Path(sys.argv[2] if len(sys.argv) == 3 else 'inst.mem')
    try:
        words = assemble(Path(sys.argv[1]).read_text(encoding='utf-8'))
        if len(words) > 8192:
            raise ValueError('Program exceeds instruction memory depth (8192 words)')
        output.write_text(''.join(f'{word:08X}\n' for word in words), encoding='ascii')
    except (ValueError, OSError) as error:
        sys.exit(f'Error: {error}')
    print(f'{len(words)} instructions -> {output}')

