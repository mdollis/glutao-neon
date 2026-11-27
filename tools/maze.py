# Gera o labirinto original (31x19, horizontal como no Atari 2600) a partir de segmentos espelhados.
W, H = 31, 19
g = [['#'] * W for _ in range(H)]
def h(y, x0, x1, c='.'):
    for x in range(x0, x1 + 1):
        for xx in (x, W - 1 - x):
            if g[y][xx] == '#': g[y][xx] = c
def v(x, y0, y1, c='.'):
    for y in range(y0, y1 + 1):
        for xx in (x, W - 1 - x):
            if g[y][xx] == '#': g[y][xx] = c
# corredores (metade esquerda; espelhado)
h(1, 1, 15); h(4, 1, 15); h(7, 1, 7); h(9, 1, 3); h(13, 1, 15); h(17, 1, 15)
h(6, 11, 15, ' '); h(11, 9, 15, ' '); h(15, 3, 11)
v(1, 1, 4); v(1, 7, 9); v(1, 13, 17); v(3, 7, 15); v(5, 0, 18); v(7, 4, 7); v(7, 13, 15)
v(9, 11, 17); v(11, 4, 11, ' '); v(11, 13, 15); v(13, 1, 4)
v(15, 13, 17)
# túnel
g[0][5] = g[0][25] = 'T'; g[18][5] = g[18][25] = 'T'
# ninho
for y in range(7, 11):
    for x in range(12, 19): g[y][x] = '#'
for y in (8, 9):
    for x in range(13, 18): g[y][x] = 'N'
g[7][15] = '-'
# energizadores
for (x, y) in ((1, 1), (29, 1), (1, 17), (29, 17)): g[y][x] = 'o'
rows = [''.join(r) for r in g]
print('\n'.join(rows))
# validação
walk = lambda x, y: 0 <= x < W and 0 <= y < H and rows[y][x] not in '#N-'
dead = []
for y in range(H):
    for x in range(W):
        if walk(x, y) and rows[y][x] != 'T':
            n = sum(walk(x + dx, y + dy) for dx, dy in ((1,0),(-1,0),(0,1),(0,-1)))
            if n < 2: dead.append((x, y))
blocks = [(x, y) for y in range(H-1) for x in range(W-1) if all(walk(x+a, y+b) for a in (0,1) for b in (0,1))]
start = (15, 13); seen = {start}; st = [start]
while st:
    x, y = st.pop()
    for dx, dy in ((1,0),(-1,0),(0,1),(0,-1)):
        nx, ny = (x+dx) % W, (y+dy) % H
        if walk(nx, ny) and (nx, ny) not in seen: seen.add((nx, ny)); st.append((nx, ny))
alls = {(x, y) for y in range(H) for x in range(W) if walk(x, y)}
print('dead ends', dead); print('2x2 open', blocks); print('unreached', alls - seen)
print('dots', sum(r.count('.') for r in rows), 'power', sum(r.count('o') for r in rows))
