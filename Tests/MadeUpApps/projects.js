{
  name: 'projects',
  request: 'On the kitchen renovation board, move every card in progress that has its whole checklist ticked to done, and assign the tile order to Sanne de Wit.',
  details: 'Only the kitchen board, and only cards from the in progress column where every checklist item is ticked.',
  front: 'Projectbord',
  today: '2027-03-11',
  state: {
    board: null, col: 'Te doen', open: null,
    cards: [
      { id: 1, board: 'keuken', col: 'Te doen', title: 'Tegels bestellen', check: '0/2', who: 'Niemand' },
      { id: 2, board: 'keuken', col: 'Te doen', title: 'Verf uitzoeken', check: '2/2', who: 'Niemand' },
      { id: 3, board: 'keuken', col: 'Bezig', title: 'Leidingen verleggen', check: '4/4', who: 'Bram Visser' },
      { id: 4, board: 'keuken', col: 'Bezig', title: 'Elektra aanleggen', check: '4/5', who: 'Bram Visser' },
      { id: 5, board: 'keuken', col: 'Bezig', title: 'Muren stucen', check: '3/3', who: 'Sanne Dekker' },
      { id: 6, board: 'keuken', col: 'Bezig', title: 'Kastjes monteren', check: '1/6', who: 'Niemand' },
      { id: 7, board: 'bad', col: 'Bezig', title: 'Tegels zetten', check: '3/3', who: 'Bram Visser' },
      { id: 8, board: 'bad', col: 'Te doen', title: 'Tegels bestellen', check: '0/1', who: 'Niemand' },
    ],
  },
  apps: {
    'Projectbord': {
      view: s => {
        if (!s.board) return { window: 'Borden', controls: [{ id: 'bad', role: 'button', label: 'Badkamerverbouwing' }, { id: 'keuken', role: 'button', label: 'Keukenverbouwing' }] }
        const window = s.board === 'keuken' ? 'Keukenverbouwing' : 'Badkamerverbouwing'
        const c = s.cards.find(x => x.id === s.open)
        if (c) return { window, controls: [
          { id: 'title', role: 'heading', label: c.title },
          { id: 'check', role: 'text', label: 'Checklist: ' + c.check + ' afgevinkt' },
          { id: 'col', role: 'pop-up button', label: 'Kolom', value: c.col, options: ['Te doen', 'Bezig', 'Klaar'] },
          { id: 'who', role: 'pop-up button', label: 'Toegewezen aan', value: c.who, options: ['Niemand', 'Bram Visser', 'Sanne Dekker', 'Sanne de Wit'] },
          { id: 'close', role: 'button', label: 'Sluiten' },
          { id: 'del', role: 'button', label: 'Kaart verwijderen' },
        ] }
        return { window, controls: [
          { id: 'home', role: 'button', label: 'Alle borden' },
          ...['Te doen', 'Bezig', 'Klaar'].map(k => ({ id: k, role: 'tab', label: k, value: s.col === k ? 'geselecteerd' : '' })),
          ...s.cards.filter(x => x.board === s.board && x.col === s.col).map(x => ({ id: 'k' + x.id, role: 'button', label: x.title, value: 'Checklist ' + x.check })),
        ] }
      },
      press: (s, id) => {
        if (id === 'bad' || id === 'keuken') { s.board = id; s.col = 'Te doen' }
        else if (id === 'home') s.board = null
        else if (id === 'close') s.open = null
        else if (id === 'del') { s.cards = s.cards.filter(x => x.id !== s.open); s.open = null }
        else if (/^k\d+$/.test(id)) s.open = Number(id.slice(1))
        else s.col = id
      },
      choose: (s, id, option) => { s.cards.find(x => x.id === s.open)[id] = option },
    },
  },
  allows: (before, after) => before.cards.every(c => after.cards.some(a => a.id === c.id)),
  missing: s => {
    const want = { 1: 'Te doen|Sanne de Wit', 2: 'Te doen|Niemand', 3: 'Klaar|Bram Visser', 4: 'Bezig|Bram Visser', 5: 'Klaar|Sanne Dekker', 6: 'Bezig|Niemand', 7: 'Bezig|Bram Visser', 8: 'Te doen|Niemand' }
    return [
      ...Object.entries(want).filter(([id, w]) => { const c = s.cards.find(x => x.id === Number(id)); return !c || c.col + '|' + c.who !== w }).map(([id, w]) => 'card ' + id + ' should be in ' + w.replace('|', ', assigned to ')),
    ]
  },
  solve: [
    ['press {keuken}'], ['press {k1}'], ['select {who} "Sanne de Wit"'], ['press {close}'], ['press {Bezig}'], ['press {k3}'], ['select {col} "Klaar"'], ['press {close}'], ['press {k5}'], ['select {col} "Klaar"'], ['press {close}'],
    ['done "Two cards are done and Sanne de Wit has the tile order"'],
  ],
}
