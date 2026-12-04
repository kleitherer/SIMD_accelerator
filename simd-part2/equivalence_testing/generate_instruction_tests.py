import argparse
from pathlib import Path


def pack(values, width):
    return ''.join(format(value & ((1 << width) - 1), f'0{width}b') for value in values)


class Program:
    def __init__(self, width, pe_count):
        self.width = width
        self.pe_count = pe_count
        self.mode = f'INT{width}'
        self.lanes = 32 // width
        self.lane_count = pe_count*self.lanes
        self.matrix = ['0'*(32*pe_count)]
        self.vector = ['0'*32]
        self.instructions = []
        self.output_count = 0
        self.write()
        self.operation('OUT')
        self.write()

    def instruction(self, memory='NOP', operation='NOP', count=1, a_inc=0, b_inc=0):
        opcode, *args = operation.split()
        operation = ' '.join([opcode, self.mode] + args)
        self.instructions.append(f'{memory} | {operation} | {count} {a_inc} {b_inc}')

    def operation(self, operation, shift=0):
        self.instruction(operation=operation + (f' {shift}' if operation == 'RND' else ''))

    def write(self):
        self.instruction(memory=f'WRITE {self.output_count}')
        self.output_count += 1

    def read(self, values, scalar, operation='MAC', count=1):
        matrix = [values[i % len(values)] for i in range(self.lane_count)]
        vector = [scalar[i % len(scalar)] for i in range(self.lanes)]
        address = len(self.matrix)
        self.matrix.append(pack(matrix, self.width))
        self.vector.append(pack(vector, self.width))
        self.instruction(f'READ {self.mode} {address} {address*self.lanes}', operation, count)

    def save(self, directory):
        directory.mkdir(parents=True, exist_ok=True)
        (directory/'program.asm').write_text('\n'.join(self.instructions)+'\n')
        for name, entries, depth, bits in [('mem0.bits', self.matrix, 65536, 32*self.pe_count),
                                           ('mem1.bits', self.vector, 16384, 32)]:
            (directory/name).write_text('\n'.join(entries + ['0'*bits]*(depth-len(entries)))+'\n')
        assert len(self.instructions) < 128


def generate(width, pe_count, directory):
    low, high = -(1 << (width-1)), (1 << (width-1))-1
    cases = [([5, 7, -5, -7, 4, -4, 0, 1], [1], 1, 1),
             ([3, 11, 5, 7, -1, -5, -3, -7], [1], 1, 2),
             ([high, low, high-1, low+1, 0, 1, -1], [1], 2, 0),
             ([low, high, low+1, high-1], [low], 1, 16),
             ([low, high, 1, -1, 0], [high], 1, 15),
             ([low, high, high-1, low+1], [low], 1, 31)]
    cases += [([low, high, -3, 3, -1, 1, 0], [1], 1, shift) for shift in range(32)]
    batch = 0
    test = Program(width, pe_count)
    for values, scalar, count, shift in cases:
        if len(test.instructions) + 15 >= 128:
            test.save(directory/f'int{width}-{batch}')
            batch += 1
            test = Program(width, pe_count)
        test.operation('CLR')
        test.write()
        test.read(values, scalar, count=count)
        test.write()
        test.operation('OUT')
        test.write()
        test.operation('RND', shift)
        test.write()
        test.operation('OUT')
        test.write()
        test.operation('NOP')
        test.write()
        test.operation('OUT')
        test.write()
    test.save(directory/f'int{width}-{batch}')
    test = Program(width, pe_count)
    test.operation('CLR')
    test.read([high, low, 4, -4], [-5], 'PASS')
    test.operation('OUT')
    test.write()
    test.read([low, high, 3, -3], [1], 'PASS')
    test.write()
    test.operation('OUT')
    test.write()
    test.read([low, high, 3, -3], [1])
    test.write()
    test.operation('OUT')
    test.write()
    test.operation('CLR')
    test.write()
    test.operation('OUT')
    test.write()
    for a_inc, b_inc in [(1, 0), (0, 1), (1, 1)]:
        test.operation('CLR')
        a_address, b_address = len(test.matrix), len(test.vector)*test.lanes
        matrices = [[((i+j)%7)-3 for i in range(test.lane_count)] for j in range(3)]
        vectors = [[((i+j)%5)-2 for i in range(test.lanes)] for j in range(3)]
        test.matrix += [pack(values, width) for values in matrices]
        test.vector += [pack(values, width) for values in vectors]
        test.instruction(f'READ {test.mode} {a_address} {b_address}', 'MAC', 3, a_inc, b_inc)
        test.operation('OUT')
        test.write()
    test.instruction(memory=f'WRITE {test.output_count}', count=3, a_inc=1)
    test.output_count += 3
    test.operation('CLR')
    test.read([low], [high], count=2)
    test.read([low], [2])
    test.operation('OUT')
    test.write()
    test.operation('RND', min(2*width, 31))
    test.operation('OUT')
    test.write()
    test.operation('CLR')
    test.read([high], [-5], 'PASS')
    test.operation('OUT')
    test.write()
    for repeat in range(3):
        test.operation('RND', 1)
        test.write()
        test.operation('OUT')
        test.write()
    test.width = {8: 16, 16: 32, 32: 8}[width]
    test.mode = f'INT{test.width}'
    test.lanes = 32 // test.width
    test.lane_count = pe_count*test.lanes
    test.operation('CLR')
    test.read([-2, 3, -4, 5], [-1])
    test.operation('OUT')
    test.write()
    test.save(directory/f'int{width}-{batch+1}')


def generate_matrix(width, pe_count, directory):
    test = Program(width, pe_count)
    rows, cols = test.lane_count+3, 7
    scale = {8: 16, 16: 4096, 32: 1 << 27}[width]
    matrix = [[(((i*7+j*3)%9)-4)*scale for j in range(cols)] for i in range(rows)]
    vector = [1, -2, 3, -1, 2, -3, 1]
    base = len(test.vector)*test.lanes
    for start in range(0, cols, test.lanes):
        values = vector[start:start+test.lanes]
        values += [0]*(test.lanes-len(values))
        test.vector.append(pack(list(reversed(values)), width))
    for start in range(0, rows, test.lane_count):
        address = len(test.matrix)
        for column in range(cols):
            test.matrix.append(pack([matrix[row][column] if row < rows else 0
                                     for row in range(start, start+test.lane_count)], width))
        test.operation('CLR')
        test.instruction(f'READ {test.mode} {address} {base}', 'MAC', cols, 1, 1)
        test.operation('OUT')
        test.write()
    test.save(directory/f'matrix-int{width}')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('output', type=Path)
    parser.add_argument('--pe_count', type=int, default=16)
    args = parser.parse_args()
    for width in (8, 16, 32):
        generate(width, args.pe_count, args.output)
        generate_matrix(width, args.pe_count, args.output)
