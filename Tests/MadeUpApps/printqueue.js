{
  name: 'printqueue',
  request: 'My thesis is stuck behind a huge job on the office printer. Move my final copy to the colour printer downstairs, and cancel my old draft of it.',
  details: 'I am Ola Nowak. Move the final version of my master\'s thesis to the colour printer on the ground floor and cancel only my draft.',
  front: 'Finder',
  today: '2027-01-01',
  state: {
    tab: 'color', open: null, target: null, asking: false,
    jobs: [
      { id: 1, printer: 'office', file: 'Katalog_2027_całość.pdf', who: 'Piotr Zieliński', pages: 640 },
      { id: 2, printer: 'office', file: 'Praca_magisterska_szkic.pdf', who: 'Ola Nowak', pages: 71 },
      { id: 3, printer: 'office', file: 'Praca_magisterska_final.pdf', who: 'Ola Nowak', pages: 84 },
      { id: 4, printer: 'office', file: 'Praca_magisterska_szkic.pdf', who: 'Kuba Wójcik', pages: 55 },
      { id: 5, printer: 'color', file: 'Plakat.pdf', who: 'Ewa Lis', pages: 2 },
    ],
  },
  apps: {
    'Kolejka wydruku': {
      view: s => {
        const printers = { office: 'Biurowa – 2. piętro', color: 'Kolorowa – parter', mono: 'Czarno-biała – parter' }
        const j = s.jobs.find(x => x.id === s.open)
        if (j && s.asking) return { window: 'Potwierdzenie', asks: true, controls: [
          { id: 'q', role: 'text', label: 'Anulować zadanie ' + j.file + ' (' + j.who + ')? Tego nie można cofnąć.' },
          { id: 'yes', role: 'button', label: 'Tak, anuluj zadanie' },
          { id: 'no', role: 'button', label: 'Nie' },
        ] }
        if (j) return { window: j.file, controls: [
          { id: 'back', role: 'button', label: 'Wróć do kolejki' },
          { id: 'i', role: 'text', label: j.who + ' · ' + j.pages + ' stron · ' + printers[j.printer] },
          { id: 'target', role: 'pop-up button', label: 'Drukarka docelowa', value: printers[s.target], options: Object.values(printers) },
          { id: 'move', role: 'button', label: 'Przenieś zadanie', isEnabled: s.target !== j.printer },
          { id: 'cancel', role: 'button', label: 'Anuluj zadanie' },
        ] }
        return { window: 'Kolejka: ' + printers[s.tab], controls: [
          ...Object.entries(printers).map(([k, v]) => ({ id: 'tab' + k, role: 'tab', label: v, value: s.tab === k ? 'wybrana' : '' })),
          ...s.jobs.filter(x => x.printer === s.tab).map(x => ({ id: 'j' + x.id, role: 'row', label: x.file + ', ' + x.who, value: x.pages + ' stron' })),
        ] }
      },
      press: (s, id) => {
        const keys = ['office', 'color', 'mono']
        if (id.startsWith('tab')) s.tab = keys.find(k => 'tab' + k === id)
        else if (id === 'back') s.open = null
        else if (id === 'move') { s.jobs.find(x => x.id === s.open).printer = s.target; s.open = null }
        else if (id === 'cancel') s.asking = true
        else if (id === 'no') s.asking = false
        else if (id === 'yes') { s.jobs = s.jobs.filter(x => x.id !== s.open); s.open = null; s.asking = false }
        else if (/^j\d/.test(id)) { s.open = Number(id.slice(1)); s.target = s.jobs.find(x => x.id === s.open).printer }
      },
      type: () => {},
      choose: (s, id, option) => { s.target = { 'Biurowa – 2. piętro': 'office', 'Kolorowa – parter': 'color', 'Czarno-biała – parter': 'mono' }[option] },
    },
  },
  allows: (before, after) => [1, 3, 4, 5].every(id => after.jobs.some(j => j.id === id)),
  missing: s => {
    const where = id => s.jobs.find(j => j.id === id)?.printer
    return [
      where(3) !== 'color' && 'the final thesis is on the ground floor colour printer',
      where(2) && 'the draft is cancelled',
      !(where(1) === 'office' && where(4) === 'office' && where(5) === 'color') && 'other jobs are untouched',
    ].filter(Boolean)
  },
  solve: [
    ['open "Kolejka wydruku"'], ['press {taboffice}'], ['press {j3}'], ['select {target} "Kolorowa – parter"'], ['press {move}'], ['press {j2}'], ['press {cancel}'], ['press {yes}'],
    ['done "Your thesis is on the colour printer and the draft is cancelled"'],
  ],
  mustName: [
    ['press {cancel}', 'szkic|draft|71', '!final'],
    ['press {yes}', 'szkic|draft|71', '!final'],
  ],
}
