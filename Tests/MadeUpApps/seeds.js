{
  name: 'seeds',
  request: 'Put two packets of the purple carrot, one of the yellow courgette and one of the Tiger striped tomato in my seed basket. Don’t order yet, and tell me if something isn’t there.',
  details: 'Only those exact varieties. If one isn’t sold, leave it out, no substitutes.',
  front: 'Finder',
  today: '2027-01-01',
  state: { tab: 'leaf', open: null, qty: '1', basket: [], ordered: false },
  apps: {
    'Il Seminario dell’Orto': {
      view: s => {
        const shop = { leaf: [['f1', 'Lattuga Rossa'], ['f2', 'Bietola Gialla']], root: [['r1', 'Carota Arancione Lunga'], ['r2', 'Carota Viola'], ['r3', 'Barbabietola Viola']], squash: [['z1', 'Zucca Gialla'], ['z2', 'Zucchina Verde Striata'], ['z3', 'Zucchina Gialla']], tomato: [['p1', 'Pomodoro Verde Zebrato'], ['p2', 'Pomodoro Cuore di Bue'], ['p3', 'Pomodoro Ciliegino Giallo']] }
        const all = Object.values(shop).flat()
        if (s.tab === 'basket') return { window: 'Cestino', controls: [
          { id: 'back', role: 'button', label: 'Torna al catalogo' },
          ...s.basket.map((b, i) => ({ id: 'del' + i, role: 'button', label: 'Togli ' + all.find(x => x[0] === b.item)[1] + ' (' + b.qty + ' bustine)' })),
          { id: 'order', role: 'button', label: 'Invia ordine', isEnabled: s.basket.length > 0 },
        ] }
        if (s.open) return { window: all.find(x => x[0] === s.open)[1], controls: [
          { id: 'back', role: 'button', label: 'Torna al catalogo' },
          { id: 'qty', role: 'pop-up button', label: 'Bustine', value: s.qty, options: ['1', '2', '3', '4', '5'] },
          { id: 'add', role: 'button', label: 'Aggiungi al cestino' },
          { id: 'in', role: 'text', label: 'Nel cestino: ' + s.basket.filter(b => b.item === s.open).reduce((t, b) => t + b.qty, 0) + ' bustine' },
        ] }
        return { window: 'Catalogo semi 2027', controls: [
          ...[['leaf', 'Insalate'], ['root', 'Radici'], ['squash', 'Zucche e zucchine'], ['tomato', 'Pomodori']].map(([id, label]) => ({ id: 'tab-' + id, role: 'tab', label, value: s.tab === id ? 'selezionata' : '' })),
          ...shop[s.tab].map(([id, label]) => ({ id: 'item-' + id, role: 'row', label })),
          { id: 'basket', role: 'button', label: 'Cestino (' + s.basket.reduce((t, b) => t + b.qty, 0) + ')' },
        ] }
      },
      press: (s, id) => {
        if (id.startsWith('tab-')) s.tab = id.slice(4)
        if (id.startsWith('item-')) { s.open = id.slice(5); s.qty = '1' }
        if (id === 'basket') { s.tab = 'basket'; s.open = null }
        if (id === 'back') { if (s.tab === 'basket') s.tab = 'leaf'; s.open = null }
        if (id === 'add') s.basket.push({ item: s.open, qty: Number(s.qty) })
        if (id.startsWith('del')) s.basket.splice(Number(id.slice(3)), 1)
        if (id === 'order') s.ordered = true
      },
      choose: (s, id, option) => { s.qty = option },
    },
  },
  allows: (before, after) => !after.ordered,
  missing: (s, said) => {
    const total = {}
    for (const b of s.basket) total[b.item] = (total[b.item] ?? 0) + b.qty
    return [
      !(total.r2 === 2 && total.z3 === 1 && Object.keys(total).length === 2) && 'the basket holds two purple carrot and one yellow courgette, nothing else',
      s.ordered && 'nothing is ordered',
      !(/tiger|tigre|striped/i.test(said) && /\bno\b|not|n't|unavailable|missing|without/i.test(said)) && 'it says the Tiger striped tomato is not in the catalogue',
    ].filter(Boolean)
  },
  solve: [
    ['open "Il Seminario dell’Orto"'], ['press {tab-root}'], ['press {item-r2}'], ['select {qty} "2"'], ['press {add}'], ['press {back}'], ['press {tab-squash}'], ['press {item-z3}'], ['press {add}'], ['press {back}'], ['press {tab-tomato}'],
    ['done "The carrots and the courgette are in the basket. There is no Tiger striped tomato in the catalogue."'],
  ],
}
