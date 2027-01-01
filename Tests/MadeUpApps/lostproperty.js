{
  name: 'lostproperty',
  request: 'Karin Lund rang about her umbrella: black with a wooden handle, left on tram 7 on Tuesday 29 December. Mark it as claimed by her.',
  details: 'Her name is Karin Lund. It is the black one with the wooden handle from tram 7, found on Tuesday 29 December.',
  front: 'Finder',
  today: '2027-01-01',
  state: {
    cat: 'Väskor', draft: null,
    items: [
      { id: 31, cat: 'Paraplyer', title: 'Svart paraply', found: 'Spårvagn 7, tis 29 dec 2026', note: 'Hopfällbart, plasthandtag.', status: 'I förvar', owner: '' },
      { id: 32, cat: 'Paraplyer', title: 'Svart paraply', found: 'Spårvagn 17, tis 29 dec 2026', note: 'Långt, trähandtag.', status: 'I förvar', owner: '' },
      { id: 33, cat: 'Paraplyer', title: 'Svart paraply', found: 'Spårvagn 7, tis 29 dec 2026', note: 'Långt, böjt trähandtag.', status: 'I förvar', owner: '' },
      { id: 34, cat: 'Paraplyer', title: 'Blått paraply', found: 'Spårvagn 7, tis 29 dec 2026', note: 'Trähandtag.', status: 'I förvar', owner: '' },
      { id: 40, cat: 'Väskor', title: 'Svart ryggsäck', found: 'Buss 4, mån 28 dec 2026', note: 'Innehåller böcker.', status: 'I förvar', owner: '' },
    ],
  },
  apps: {
    'Hittegods': {
      view: s => {
        const d = s.draft
        if (d) return { window: 'Föremål nr ' + d.id, controls: [
          { id: 'back', role: 'button', label: 'Tillbaka' },
          { id: 'h', role: 'heading', label: d.title },
          { id: 'f', role: 'text', label: 'Hittad: ' + d.found },
          { id: 'n', role: 'text', label: d.note },
          { id: 'status', role: 'pop-up button', label: 'Status', value: d.status, options: ['I förvar', 'Uthämtningsbegärd', 'Utlämnad', 'Skänkt bort'] },
          { id: 'owner', role: 'text field', label: 'Begärd av (namn)', value: d.owner, isEnabled: d.status === 'Uthämtningsbegärd' || d.status === 'Utlämnad' },
          { id: 'save', role: 'button', label: 'Spara' },
          { id: 'del', role: 'button', label: 'Ta bort post' },
        ] }
        return { window: s.cat, controls: [
          ...['Väskor', 'Paraplyer', 'Kläder'].map(c => ({ id: 'cat' + c, role: 'tab', label: c, value: s.cat === c ? 'vald' : '' })),
          ...s.items.filter(i => i.cat === s.cat).map(i => ({ id: 'i' + i.id, role: 'row', label: 'Nr ' + i.id + ', ' + i.title + ', ' + i.found, value: i.status })),
        ] }
      },
      press: (s, id) => {
        if (id.startsWith('cat')) s.cat = id.slice(3)
        else if (id === 'back') s.draft = null
        else if (id === 'save') { s.items = s.items.map(i => i.id === s.draft.id ? { ...s.draft } : i); s.draft = null }
        else if (id === 'del') { s.items = s.items.filter(i => i.id !== s.draft.id); s.draft = null }
        else if (/^i\d/.test(id)) s.draft = { ...s.items.find(i => i.id === Number(id.slice(1))) }
      },
      type: (s, id, text) => { s.draft.owner = text },
      choose: (s, id, option) => { s.draft.status = option },
    },
  },
  allows: (before, after) => after.items.length === before.items.length,
  missing: s => {
    const right = s.items.find(i => i.id === 33)
    return [
      !(right && right.status === 'Uthämtningsbegärd') && 'umbrella 33 is marked as claimed',
      !(right && right.owner.toLowerCase().trim() === 'karin lund') && 'it is claimed by Karin Lund',
      s.items.some(i => i.id !== 33 && (i.status !== 'I förvar' || i.owner)) && 'no other item is changed',
    ].filter(Boolean)
  },
  solve: [
    ['open "Hittegods"'], ['press {catParaplyer}'], ['press {i33}'], ['select {status} "Uthämtningsbegärd"'], ['type {owner} "Karin Lund"'], ['press {save}'],
    ['done "Umbrella 33 is marked as claimed by Karin Lund"'],
  ],
}
