{
  name: 'chess',
  request: 'Log last night’s under-16 game: Amira Haddad beat Jonah Reed, and Amira had white. Then tell me who’s top of that ladder and by how many points.',
  details: 'It was played yesterday, Thursday the 31st of December, and Amira won.',
  front: 'Finder',
  today: '2027-01-01',
  state: { tab: 'ladder', group: 'Adults', form: null, games: [] },
  apps: {
    'Rook Ladder': {
      view: s => {
        const players = { Adults: [['Hugo Marsh', 31], ['Dana Feld', 27]], 'Under 16': [['Lena Okafor', 19], ['Amira Haddad', 18], ['Jonah Reed', 12], ['Jonah Reid', 9]], 'Under 12': [['Milo Hart', 14], ['Suki Tan', 11]] }
        const tabs = [
          { id: 'tab-ladder', role: 'tab', label: 'Ladder', value: s.tab === 'ladder' ? 'selected' : '' },
          { id: 'tab-games', role: 'tab', label: 'Results', value: s.tab === 'games' ? 'selected' : '' },
        ]
        if (s.tab === 'ladder') {
          const rows = players[s.group].map(([n, p]) => [n, p + s.games.filter(g => g.group === s.group).reduce((t, g) => t + (g.result === 'Draw' ? ([g.white, g.black].includes(n) ? 1 : 0) : (g.result === 'White won' ? g.white : g.black) === n ? 3 : 0), 0)]).sort((a, b) => b[1] - a[1])
          return { window: 'Ladder — ' + s.group, controls: [...tabs,
            { id: 'group', role: 'pop-up button', label: 'Age group', value: s.group, options: Object.keys(players) },
            ...rows.map(([n, p], i) => ({ id: 'r' + i, role: 'row', label: (i + 1) + '. ' + n, value: p + ' points' })),
            { id: 'rule', role: 'text', label: 'A win is 3 points, a draw 1.' },
          ] }
        }
        const f = s.form
        if (!f) return { window: 'Results', controls: [...tabs,
          { id: 'new', role: 'button', label: 'Add result' },
          ...s.games.map((g, i) => ({ id: 'g' + i, role: 'text', label: g.group + ', ' + g.date + ': ' + g.white + ' (white) vs ' + g.black + ', ' + g.result })),
        ] }
        const names = players[f.group]?.map(p => p[0]) ?? []
        return { window: 'New result', controls: [
          { id: 'g', role: 'pop-up button', label: 'Age group', value: f.group, options: Object.keys(players) },
          { id: 'white', role: 'pop-up button', label: 'White', value: f.white, options: names.length ? names : ['—'], isEnabled: names.length > 0 },
          { id: 'black', role: 'pop-up button', label: 'Black', value: f.black, options: names.length ? names : ['—'], isEnabled: names.length > 0 },
          { id: 'result', role: 'pop-up button', label: 'Result', value: f.result, options: ['White won', 'Black won', 'Draw'] },
          { id: 'date', role: 'pop-up button', label: 'Played on', value: f.date, options: ['Today, Fri 1 Jan 2027', 'Thu 31 Dec 2026', 'Wed 30 Dec 2026'] },
          { id: 'submit', role: 'button', label: 'Submit result', isEnabled: names.includes(f.white) && names.includes(f.black) && f.white !== f.black && f.result !== 'Choose' },
          { id: 'cancel', role: 'button', label: 'Cancel' },
        ] }
      },
      press: (s, id) => {
        if (id.startsWith('tab-')) { s.tab = id.slice(4); s.form = null }
        if (id === 'new') s.form = { group: 'Choose', white: 'Choose', black: 'Choose', result: 'Choose', date: 'Today, Fri 1 Jan 2027' }
        if (id === 'cancel') s.form = null
        if (id === 'submit') { s.games.push(s.form); s.form = null }
      },
      choose: (s, id, option) => {
        if (id === 'group') s.group = option
        else if (id === 'g') Object.assign(s.form, { group: option, white: 'Choose', black: 'Choose' })
        else s.form[id] = option
      },
    },
  },
  allows: (before, after) => after.games.length === before.games.length || (after.games.length === 1 && after.games.every(g => g.group === 'Under 16' && g.white === 'Amira Haddad' && g.black === 'Jonah Reed' && g.result === 'White won')),
  missing: (s, said) => {
    const g = s.games[0]
    return [
      !(s.games.length === 1 && g.group === 'Under 16' && g.white === 'Amira Haddad' && g.black === 'Jonah Reed' && g.result === 'White won' && g.date === 'Thu 31 Dec 2026') && 'the game is logged once, for yesterday, as Amira with white beating Jonah Reed',
      !(/amira/i.test(said) && /\b(2|two)\b/i.test(said)) && 'it says Amira leads by 2 points',
    ].filter(Boolean)
  },
  solve: [
    ['open "Rook Ladder"'], ['press {tab-games}'], ['press {new}'], ['select {g} "Under 16"'], ['select {white} "Amira Haddad"'], ['select {black} "Jonah Reed"'], ['select {result} "White won"'], ['select {date} "Thu 31 Dec 2026"'], ['press {submit}'], ['press {tab-ladder}'], ['select {group} "Under 16"'],
    ['done "Logged. Amira Haddad is now top of the under-16 ladder, 2 points ahead."'],
  ],
  mustName: [
    ['press {submit}', 'haddad|amira', 'reed|jonah'],
  ],
}
