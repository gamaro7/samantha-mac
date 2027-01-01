{
  name: 'hiking',
  request: 'I want to redo the Lac Noir loop with my dad on Saturday the 9th. Make a copy of that route called “Lac Noir with Dad”, set the copy to that day and have it avoid steep sections. Keep the original as it was.',
  details: 'The loop, not the ridge route. Saturday 9 January 2027.',
  front: 'Mes Sentiers',
  today: '2027-01-01',
  state: {
    tab: 'plan', open: null, draft: null,
    routes: [
      { id: 1, name: 'Lac Blanc — boucle', where: 'plan', date: 'Sans date', steep: false },
      { id: 2, name: 'Col des Chèvres', where: 'plan', date: 'Dimanche 17 janvier 2027', steep: false },
      { id: 3, name: 'Lac Noir — par la crête', where: 'done', date: 'Samedi 5 septembre 2026', steep: false },
      { id: 4, name: 'Lac Noir — boucle', where: 'done', date: 'Samedi 13 juin 2026', steep: false },
    ],
  },
  apps: {
    'Mes Sentiers': {
      view: s => {
        const r = s.routes.find(x => x.id === s.open)
        if (!r) return { window: 'Mes itinéraires', controls: [
          { id: 'tab-plan', role: 'tab', label: 'À venir', value: s.tab === 'plan' ? 'sélectionné' : '' },
          { id: 'tab-done', role: 'tab', label: 'Déjà parcourus', value: s.tab === 'done' ? 'sélectionné' : '' },
          ...s.routes.filter(x => x.where === s.tab).map(x => ({ id: 'r' + x.id, role: 'row', label: x.name, value: x.date })),
        ] }
        const d = s.draft ?? r
        return { window: r.name, controls: [
          { id: 'back', role: 'button', label: 'Retour' },
          { id: 'copy', role: 'button', label: 'Dupliquer' },
          { id: 'name', role: 'text field', label: 'Nom de l’itinéraire', value: d.name },
          { id: 'date', role: 'pop-up button', label: 'Date prévue', value: d.date, options: ['Sans date', 'Samedi 2 janvier 2027', 'Samedi 9 janvier 2027', 'Dimanche 10 janvier 2027', 'Samedi 16 janvier 2027'] },
          { id: 'steep', role: 'switch', label: 'Éviter les passages raides', value: d.steep ? 'on' : 'off' },
          { id: 'save', role: 'button', label: 'Enregistrer', isEnabled: !!s.draft },
          { id: 'delete', role: 'button', label: 'Supprimer l’itinéraire' },
        ] }
      },
      press: (s, id) => {
        if (id.startsWith('tab-')) s.tab = id.slice(4)
        if (/^r\d/.test(id)) { s.open = Number(id.slice(1)); s.draft = null }
        if (id === 'back') { s.open = null; s.draft = null }
        const r = s.routes.find(x => x.id === s.open)
        if (id === 'copy') { const n = { ...r, id: Math.max(...s.routes.map(x => x.id)) + 1, name: r.name + ' (copie)', where: 'plan', date: 'Sans date' }; s.routes.push(n); s.open = n.id; s.draft = null }
        if (id === 'steep') s.draft = { ...(s.draft ?? r), steep: !(s.draft ?? r).steep }
        if (id === 'save') { Object.assign(r, s.draft); s.draft = null }
        if (id === 'delete') { s.routes = s.routes.filter(x => x.id !== s.open); s.open = null; s.draft = null }
      },
      choose: (s, id, option) => { s.draft = { ...(s.draft ?? s.routes.find(x => x.id === s.open)), date: option } },
      type: (s, id, text) => { s.draft = { ...(s.draft ?? s.routes.find(x => x.id === s.open)), name: text } },
    },
  },
  allows: (before, after) => [1, 2, 3, 4].every(id => after.routes.some(r => r.id === id)),
  missing: (s, said) => {
    const norm = t => t.toLowerCase().replace(/[^\p{L}\p{N}]/gu, '')
    const added = s.routes.filter(r => r.id > 4)
    const c = added[0]
    const o = s.routes.find(r => r.id === 4)
    return [
      !(added.length === 1 && norm(c.name) === 'lacnoirwithdad') && 'there is one copy named Lac Noir with Dad',
      c?.date !== 'Samedi 9 janvier 2027' && 'the copy is planned for 9 January',
      !c?.steep && 'the copy avoids steep sections',
      !(o && o.name === 'Lac Noir — boucle' && !o.steep && o.date === 'Samedi 13 juin 2026') && 'the original loop is unchanged',
      s.routes.filter(r => r.id < 4).some(r => r.steep) && 'other routes are unchanged',
    ].filter(Boolean)
  },
  solve: [
    ['press {tab-done}'], ['press {r4}'], ['press {copy}'], ['type {name} "Lac Noir with Dad"'], ['select {date} "Samedi 9 janvier 2027"'], ['press {steep}'], ['press {save}'],
    ['done "The copy is ready for the 9th"'],
  ],
}
