import sys,collections
rows=[l.split() for l in open(sys.argv[1]) if l.startswith('WSS ')]
for side in 'LR':
    r=[x for x in rows if x[1]==side]; r.sort(key=lambda x:int(x[2]))
    print(side); run=None
    for x in r:
        k=x[3]
        if run and run[0]==k: run[1].append(x)
        else:
            if run: print('  %-10s %4s-%4s n%-3d ang %s..%s v %s..%s peak %s'%(run[0],run[1][0][2],run[1][-1][2],len(run[1]),run[1][0][5],run[1][-1][5],run[1][0][6],run[1][-1][6],max(int(q[4]) for q in run[1])))
            run=(k,[x])
    if run: print('  %-10s %4s-%4s n%-3d ang %s..%s v %s'%(run[0],run[1][0][2],run[1][-1][2],len(run[1]),run[1][0][5],run[1][-1][5],run[1][0][6]))
print([l.strip() for l in open(sys.argv[1]) if l.startswith('WSSTUCK')])
