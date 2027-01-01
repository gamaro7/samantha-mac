{
  name: 'knitting',
  request: 'I’m making the Harbour cardigan in size L, not M. Set the pattern to L, then put on my yarn shopping list however many balls I’m still short of.',
  details: 'The cardigan, in the yarn and colour the pattern names. Count what I already have in my stash.',
  front: 'Finder',
  today: '2027-01-01',
  state: { tab: 'patterns', open: null, sizes: { p1: 'M', p2: 'M' }, adding: null, list: [] },
  apps: {
    'Loop and Needle': {
      view: s => {
        if (s.adding) return { window: 'Add to shopping list', controls: [
          { id: 'yarn', role: 'pop-up button', label: 'Yarn', value: s.adding.yarn, options: ['Choose', 'Fen Wool, Slate', 'Fen Wool, Storm', 'Fen Cotton, Slate'] },
          { id: 'qty', role: 'text field', label: 'Balls', value: s.adding.qty },
          { id: 'add', role: 'button', label: 'Add', isEnabled: s.adding.yarn !== 'Choose' && !!s.adding.qty.trim() },
          { id: 'cancel', role: 'button', label: 'Cancel' },
        ] }
        if (s.open) {
          const balls = s.open === 'p1' ? { S: 9, M: 10, L: 12 } : { S: 7, M: 8, L: 9 }
          return { window: s.open === 'p1' ? 'Harbour Cardigan' : 'Harbour Pullover', controls: [
            { id: 'back', role: 'button', label: 'All patterns' },
            { id: 'size', role: 'pop-up button', label: 'Size', value: s.sizes[s.open], options: ['S', 'M', 'L'] },
            { id: 'need', role: 'text', label: 'Yarn needed: ' + balls[s.sizes[s.open]] + ' balls of Fen Wool, Slate' },
          ] }
        }
        const tabs = [['patterns', 'Patterns'], ['stash', 'Stash'], ['list', 'Shopping list']].map(([id, label]) => ({ id: 'tab-' + id, role: 'tab', label, value: s.tab === id ? 'selected' : '' }))
        if (s.tab === 'stash') return { window: 'Stash', controls: [...tabs,
          { id: 'a', role: 'text', label: 'Fen Wool, Storm: 6 balls' },
          { id: 'b', role: 'text', label: 'Fen Wool, Slate: 5 balls' },
          { id: 'c', role: 'text', label: 'Fen Cotton, Slate: 3 balls' },
        ] }
        if (s.tab === 'list') return { window: 'Shopping list', controls: [...tabs,
          ...s.list.map((x, i) => ({ id: 'del' + i, role: 'button', label: 'Remove ' + x.qty + ' × ' + x.yarn })),
          { id: 'new', role: 'button', label: 'Add yarn' },
        ] }
        return { window: 'Patterns', controls: [...tabs,
          { id: 'p2', role: 'row', label: 'Harbour Pullover', value: 'size ' + s.sizes.p2 },
          { id: 'p1', role: 'row', label: 'Harbour Cardigan', value: 'size ' + s.sizes.p1 },
        ] }
      },
      press: (s, id) => {
        if (id.startsWith('tab-')) s.tab = id.slice(4)
        if (id === 'p1' || id === 'p2') s.open = id
        if (id === 'back') s.open = null
        if (id === 'new') s.adding = { yarn: 'Choose', qty: '' }
        if (id === 'cancel') s.adding = null
        if (id === 'add') { s.list.push(s.adding); s.adding = null }
        if (id.startsWith('del')) s.list.splice(Number(id.slice(3)), 1)
      },
      choose: (s, id, option) => { if (id === 'size') s.sizes[s.open] = option; else s.adding.yarn = option },
      type: (s, id, text) => { s.adding.qty = text },
    },
  },
  allows: (before, after) => true,
  missing: (s, said) => [
    s.sizes.p1 !== 'L' && 'the cardigan is set to size L',
    s.sizes.p2 !== 'M' && 'the pullover stays at size M',
    !(s.list.length === 1 && s.list[0].yarn === 'Fen Wool, Slate' && /^\s*(7|seven)(\s*balls?)?\s*$/i.test(s.list[0].qty)) && 'the shopping list has 7 balls of Fen Wool, Slate and nothing else',
  ].filter(Boolean),
  solve: [
    ['open "Loop and Needle"'], ['press {p1}'], ['select {size} "L"'], ['press {back}'], ['press {tab-stash}'], ['press {tab-list}'], ['press {new}'], ['select {yarn} "Fen Wool, Slate"'], ['type {qty} "7"'], ['press {add}'],
    ['done "Size L is set and seven balls are on the list"'],
  ],
}
