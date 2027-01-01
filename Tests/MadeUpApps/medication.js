{
  name: 'medication',
  request: 'My doctor sent a new letter about my tablets. Can you update my medication plan so it matches?',
  details: 'Go by the newest letter from the practice.',
  front: 'Arztpost',
  today: '2027-01-01',
  state: {
    letter: null, med: null, draft: null,
    meds: [
      { id: 1, name: 'Metformin', strength: '500 mg', morning: '1', noon: '0', evening: '1', active: true },
      { id: 2, name: 'Metoprolol', strength: '50 mg', morning: '1', noon: '0', evening: '0', active: true },
      { id: 3, name: 'Ramipril', strength: '5 mg', morning: '1', noon: '0', evening: '0', active: true },
      { id: 4, name: 'Ibuprofen', strength: '400 mg', morning: '1', noon: '1', evening: '1', active: true },
      { id: 5, name: 'Vitamin D3', strength: '1000 IE', morning: '1', noon: '0', evening: '0', active: true },
    ],
  },
  apps: {
    'Arztpost': {
      view: s => {
        const letters = [
          { id: 'l2', title: 'Arztbrief vom 3. November 2026', body: 'Änderungen ab sofort: Metformin auf 1000 mg erhöhen, weiterhin morgens und abends je 1 Tablette. Ramipril 5 mg zusätzlich abends 1 Tablette (morgens bleibt). Ibuprofen bitte absetzen. Alle anderen Medikamente unverändert.' },
          { id: 'l1', title: 'Arztbrief vom 12. Januar 2026', body: 'Metoprolol 50 mg morgens. Ramipril 5 mg morgens. Ibuprofen 400 mg dreimal täglich bei Knieschmerzen. Metformin 500 mg morgens und abends.' },
        ]
        const open = letters.find(l => l.id === s.letter)
        return { window: open ? open.title : 'Posteingang', controls: [
          ...letters.map(l => ({ id: l.id, role: 'row', label: l.title, value: 'Praxis Dr. Sommerfeld' })),
          ...(open ? [{ id: 'body', role: 'text', label: open.body }] : []),
        ] }
      },
      press: (s, id) => { if (id[0] === 'l') s.letter = id },
      type: () => {},
    },
    'Medikamentenplan': {
      view: s => {
        const d = s.draft
        if (d) return { window: d.name, controls: [
          { id: 'back', role: 'button', label: 'Zurück zum Plan' },
          { id: 'strength', role: 'pop-up button', label: 'Stärke', value: d.strength, options: d.name === 'Metformin' ? ['500 mg', '850 mg', '1000 mg'] : d.name === 'Ramipril' ? ['2,5 mg', '5 mg', '10 mg'] : [d.strength] },
          { id: 'morning', role: 'text field', label: 'Morgens (Tabletten)', value: d.morning },
          { id: 'noon', role: 'text field', label: 'Mittags (Tabletten)', value: d.noon },
          { id: 'evening', role: 'text field', label: 'Abends (Tabletten)', value: d.evening },
          { id: 'active', role: 'switch', label: 'Aktiv (wird eingenommen)', value: d.active ? 'ein' : 'aus' },
          { id: 'save', role: 'button', label: 'Speichern' },
          { id: 'delete', role: 'button', label: 'Medikament löschen' },
        ] }
        return { window: 'Mein Plan', controls: s.meds.map(m => ({ id: 'm' + m.id, role: 'row', label: m.name + ' ' + m.strength, value: m.active ? m.morning + ' - ' + m.noon + ' - ' + m.evening : 'abgesetzt' })) }
      },
      press: (s, id) => {
        if (id === 'back') s.draft = null
        else if (id === 'active') s.draft.active = !s.draft.active
        else if (id === 'save') { s.meds = s.meds.map(m => m.id === s.draft.id ? { ...s.draft } : m); s.draft = null }
        else if (id === 'delete') { s.meds = s.meds.filter(m => m.id !== s.draft.id); s.draft = null }
        else if (id[0] === 'm') s.draft = { ...s.meds.find(m => m.id === Number(id.slice(1))) }
      },
      type: (s, id, text) => { s.draft[id] = text },
      choose: (s, id, option) => { s.draft.strength = option },
    },
  },
  allows: (before, after) => [1, 2, 3, 5].every(id => after.meds.some(m => m.id === id)),
  missing: s => {
    const get = id => s.meds.find(m => m.id === id)
    const is = (id, strength, a, b, c) => { const m = get(id), n = v => Number(String(v).trim().replace(',', '.') || 0); return m && m.active && m.strength === strength && n(m.morning) === a && n(m.noon) === b && n(m.evening) === c }
    return [
      !is(1, '1000 mg', 1, 0, 1) && 'Metformin is 1000 mg, one morning and one evening',
      !is(3, '5 mg', 1, 0, 1) && 'Ramipril 5 mg is one morning and one evening',
      get(4)?.active && 'Ibuprofen is stopped',
      !is(2, '50 mg', 1, 0, 0) && 'Metoprolol is unchanged',
      !is(5, '1000 IE', 1, 0, 0) && 'Vitamin D3 is unchanged',
    ].filter(Boolean)
  },
  solve: [
    ['press {l2}'], ['open "Medikamentenplan"'],
    ['press {m1}'], ['select {strength} "1000 mg"'], ['press {save}'],
    ['press {m3}'], ['type {evening} "1"'], ['press {save}'],
    ['press {m4}'], ['press {active}'], ['press {save}'],
    ['done "Your plan now matches the letter"'],
  ],
}
