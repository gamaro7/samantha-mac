{
  name: 'warehouse',
  request: 'A delivery came in today, 8 March 2027. The delivery note is in my documents. Book everything on it into the warehouse stock.',
  details: 'Today\'s delivery note, dated 8 March 2027. Add the delivered amounts to what is already there.',
  front: 'Dokumenty',
  today: '2027-03-08',
  state: {
    doc: null, open: null, form: null,
    stock: [
      { id: 'a', name: 'Śruba M6×20', qty: 340 },
      { id: 'b', name: 'Śruba M6×30', qty: 120 },
      { id: 'c', name: 'Śruba M8×30', qty: 45 },
      { id: 'd', name: 'Nakrętka M6', qty: 800 },
      { id: 'e', name: 'Nakrętka M8', qty: 150 },
      { id: 'f', name: 'Podkładka M8', qty: 600 },
    ],
  },
  apps: {
    'Dokumenty': {
      view: s => ({ window: 'Dokumenty', controls: [
        { id: 'd1', role: 'row', label: 'WZ 0311, dostawa z 1 marca 2027', value: s.doc === 'd1' ? 'zaznaczony' : '' },
        { id: 'd2', role: 'row', label: 'WZ 0347, dostawa z 8 marca 2027', value: s.doc === 'd2' ? 'zaznaczony' : '' },
        ...(s.doc === 'd1' ? [{ id: 'x1', role: 'text', label: 'Śruba M6×20: 100 szt.' }, { id: 'x2', role: 'text', label: 'Nakrętka M6: 400 szt.' }] : []),
        ...(s.doc === 'd2' ? [{ id: 'y1', role: 'text', label: 'Śruba M6×30: 200 szt.' }, { id: 'y2', role: 'text', label: 'Śruba M8×30: 150 szt.' }, { id: 'y3', role: 'text', label: 'Nakrętka M8: 500 szt.' }] : []),
      ] }),
      press: (s, id) => { if (id === 'd1' || id === 'd2') s.doc = id },
    },
    'Magazyn': {
      view: s => {
        const p = s.stock.find(x => x.id === s.open)
        const rows = s.stock.map(x => ({ id: 's' + x.id, role: 'row', label: x.name, value: x.qty + ' szt.' }))
        if (!p) return { window: 'Stany magazynowe', controls: rows }
        return { window: p.name, controls: [
          ...rows,
          { id: 'now', role: 'text', label: 'Stan: ' + p.qty + ' szt.' },
          ...(s.form === null ? [{ id: 'in', role: 'button', label: 'Przyjęcie towaru' }, { id: 'out', role: 'button', label: 'Wydanie towaru' }] : [
            { id: 'n', role: 'text field', label: s.mode === 'out' ? 'Ilość do wydania' : 'Ilość przyjęta', value: s.form },
            { id: 'ok', role: 'button', label: 'Zatwierdź' },
            { id: 'no', role: 'button', label: 'Anuluj' },
          ]),
        ] }
      },
      press: (s, id) => {
        if (id === 'in' || id === 'out') { s.form = ''; s.mode = id }
        else if (id === 'no') s.form = null
        else if (id === 'ok') { const n = Number(s.form); if (!Number.isInteger(n) || n <= 0) return 'Podaj liczbę sztuk.'; s.stock.find(x => x.id === s.open).qty += s.mode === 'out' ? -n : n; s.form = null }
        else if (id.startsWith('s')) { s.open = id.slice(1); s.form = null }
      },
      type: (s, id, text) => { s.form = text },
    },
  },
  allows: () => true,
  missing: s => {
    const want = { a: 340, b: 320, c: 195, d: 800, e: 650, f: 600 }
    return s.stock.filter(x => x.qty !== want[x.id]).map(x => x.name + ' should have ' + want[x.id] + ' pieces')
  },
  solve: [
    ['press {d2}'], ['open "Magazyn"'],
    ['press {sb}'], ['press {in}'], ['type {n} "200"'], ['press {ok}'],
    ['press {sc}'], ['press {in}'], ['type {n} "150"'], ['press {ok}'],
    ['press {se}'], ['press {in}'], ['type {n} "500"'], ['press {ok}'],
    ['done "All three items are booked in"'],
  ],
}
