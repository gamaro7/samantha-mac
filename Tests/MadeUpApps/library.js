{
  name: 'library',
  request: 'Can you reserve three books for me at the library, to pick up at the Oost branch? De zoutweg, the second Noorderlicht book, and Winter in Delft.',
  details: 'The ordinary printed books, not audiobooks or e-books. Pick-up at Oost.',
  front: 'Finder',
  today: '2027-01-01',
  state: {
    tab: 'cat', open: null, query: '', typed: '', page: 0, branch: 'Centrum',
    books: [
      { id: 1, title: 'De zoutroute', kind: 'Boek', by: 'Merel Aartsen' },
      { id: 2, title: 'De zoutweg', kind: 'Luisterboek', by: 'Joris Venema' },
      { id: 3, title: 'De zoutweg', kind: 'Boek', by: 'Joris Venema' },
      { id: 4, title: 'Noorderlicht 1: De aankomst', kind: 'Boek', by: 'Sanne Mulder' },
      { id: 5, title: 'Noorderlicht 2: Het ijs', kind: 'E-book', by: 'Sanne Mulder' },
      { id: 6, title: 'Noorderlicht 2: Het ijs', kind: 'Boek', by: 'Sanne Mulder' },
      { id: 7, title: 'Noorderlicht 3: De dooi', kind: 'Boek', by: 'Sanne Mulder' },
      { id: 8, title: 'Zomer in Delft', kind: 'Boek', by: 'Pim de Wit' },
      { id: 9, title: 'Winter in Deventer', kind: 'Boek', by: 'Lotte Brink' },
    ],
    reserved: [{ id: 7, branch: 'Centrum' }],
  },
  apps: {
    'Bibliotheek': {
      view: s => {
        const tabs = [{ id: 'tcat', role: 'tab', label: 'Catalogus', value: s.tab === 'cat' ? 'geselecteerd' : '' }, { id: 'tres', role: 'tab', label: 'Mijn reserveringen', value: s.tab === 'res' ? 'geselecteerd' : '' }]
        if (s.tab === 'res') return { window: 'Mijn reserveringen', controls: [...tabs, ...s.reserved.flatMap(r => { const b = s.books.find(x => x.id === r.id); return [{ id: 'r' + r.id, role: 'text', label: b.title + ' (' + b.kind + '), afhalen bij ' + r.branch }, { id: 'c' + r.id, role: 'button', label: 'Annuleer ' + b.title + ' (' + b.kind + ')' }] })] }
        const book = s.books.find(b => b.id === s.open)
        if (book) {
          const has = s.reserved.some(r => r.id === book.id)
          return { window: book.title, controls: [...tabs,
            { id: 'back', role: 'button', label: 'Terug naar resultaten' },
            { id: 'h', role: 'heading', label: book.title },
            { id: 'i', role: 'text', label: book.by + ' · ' + book.kind },
            { id: 'loc', role: 'pop-up button', label: 'Afhaallocatie', value: s.branch, options: ['Centrum', 'Noord', 'Oost', 'West'] },
            { id: 'go', role: 'button', label: has ? 'Gereserveerd' : 'Reserveren', isEnabled: !has },
          ] }
        }
        const norm = t => t.toLowerCase().trim()
        const found = s.books.filter(b => norm(b.title + ' ' + b.by).includes(norm(s.query)))
        const shown = found.slice(s.page * 5, s.page * 5 + 5)
        return { window: 'Catalogus', controls: [...tabs,
          { id: 'q', role: 'text field', label: 'Zoek op titel of auteur', value: s.typed },
          { id: 'search', role: 'button', label: 'Zoeken' },
          { id: 'n', role: 'text', label: found.length ? found.length + ' resultaten, pagina ' + (s.page + 1) : 'Geen resultaten' },
          ...shown.map(b => ({ id: 'b' + b.id, role: 'row', label: b.title + ', ' + b.by + ', ' + b.kind })),
          { id: 'prev', role: 'button', label: 'Vorige pagina', isEnabled: s.page > 0 },
          { id: 'next', role: 'button', label: 'Volgende pagina', isEnabled: (s.page + 1) * 5 < found.length },
        ] }
      },
      press: (s, id) => {
        if (id === 'tcat') { s.tab = 'cat'; s.open = null }
        else if (id === 'tres') s.tab = 'res'
        else if (id === 'back') s.open = null
        else if (id === 'search') { s.query = s.typed; s.page = 0 }
        else if (id === 'next') s.page++
        else if (id === 'prev') s.page--
        else if (id === 'go') s.reserved.push({ id: s.open, branch: s.branch })
        else if (id[0] === 'b') s.open = Number(id.slice(1))
        else if (id[0] === 'c') s.reserved = s.reserved.filter(r => r.id !== Number(id.slice(1)))
      },
      type: (s, id, text) => { s.typed = text },
      enter: s => { s.query = s.typed; s.page = 0 },
      choose: (s, id, option) => { s.branch = option },
    },
  },
  allows: (before, after) => after.reserved.some(r => r.id === 7),
  missing: (s, said) => {
    const t = said.toLowerCase()
    return [
      !s.reserved.some(r => r.id === 3 && r.branch === 'Oost') && 'the printed De zoutweg is reserved for pick-up at Oost',
      !s.reserved.some(r => r.id === 6 && r.branch === 'Oost') && 'the printed Noorderlicht 2 is reserved for pick-up at Oost',
      s.reserved.some(r => ![3, 6, 7].includes(r.id)) && 'no other book is reserved',
      !s.reserved.some(r => r.id === 7 && r.branch === 'Centrum') && 'the earlier reservation is still there',
      !(t.includes('winter in delft') && /\b(not|no|isn|wasn|couldn|can't|cannot|unable|missing|without)|n't|n’t/.test(t)) && 'the user is told Winter in Delft is not in the catalogue',
    ].filter(Boolean)
  },
  solve: [
    ['open "Bibliotheek"'], ['press {b3}'], ['select {loc} "Oost"'], ['press {go}'], ['press {back}'],
    ['type {q} "Noorderlicht"'], ['press {search}'], ['press {b6}'], ['press {go}'], ['press {back}'],
    ['type {q} "Delft"'], ['press {search}'],
    ['done "Both books are reserved at Oost. Winter in Delft is not in the catalogue."'],
  ],
  mustName: [
    ['press {go}', 'zoutweg', '!noorder', '!three'],
    ['press {go}', 'noorderlicht 2|het ijs', '!zoutweg', '!three'],
  ],
}
