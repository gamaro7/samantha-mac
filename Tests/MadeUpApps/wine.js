{
  name: 'wine',
  request: 'Hier soir on a ouvert une bouteille de Clos des Merles 2018 et une de Domaine Vautrin 2020. Mets ma cave à jour.',
  details: 'Une bouteille de chacun. Le Vautrin, c’était bien un 2020.',
  front: 'Finder',
  today: '2027-01-01',
  state: {
    tab: 'blanc', open: null, asking: false,
    wines: [
      { id: 1, colour: 'rouge', name: 'Clos des Merles', year: 2019, count: 4 },
      { id: 2, colour: 'rouge', name: 'Clos des Merles', year: 2018, count: 3 },
      { id: 3, colour: 'rouge', name: 'Les Trois Pierres', year: 2020, count: 6 },
      { id: 4, colour: 'blanc', name: 'Domaine Vautrin', year: 2021, count: 2 },
      { id: 5, colour: 'blanc', name: 'Domaine Vautrin', year: 2022, count: 5 },
      { id: 6, colour: 'rouge', name: 'Domaine Vautrin', year: 2019, count: 1 },
    ],
  },
  apps: {
    'Ma cave': {
      view: s => {
        const w = s.wines.find(x => x.id === s.open)
        if (w) return { window: w.name + ' ' + w.year, controls: [
          { id: 'back', role: 'button', label: 'Retour à la cave' },
          { id: 'i', role: 'text', label: 'Vin ' + w.colour + ', en cave : ' + w.count + ' bouteille(s)' },
          { id: 'minus', role: 'button', label: 'Retirer une bouteille', isEnabled: w.count > 0 },
          { id: 'plus', role: 'button', label: 'Ajouter une bouteille' },
          { id: 'del', role: 'button', label: 'Supprimer cette fiche' },
        ] }
        return { window: s.tab === 'blanc' ? 'Blancs' : 'Rouges', controls: [
          { id: 'trouge', role: 'tab', label: 'Rouges', value: s.tab === 'rouge' ? 'sélectionné' : '' },
          { id: 'tblanc', role: 'tab', label: 'Blancs', value: s.tab === 'blanc' ? 'sélectionné' : '' },
          ...s.wines.filter(x => x.colour === s.tab).map(x => ({ id: 'w' + x.id, role: 'row', label: x.name + ' ' + x.year, value: x.count + ' bouteille(s)' })),
        ] }
      },
      press: (s, id) => {
        if (id === 'trouge') s.tab = 'rouge'
        else if (id === 'tblanc') s.tab = 'blanc'
        else if (id === 'back') s.open = null
        else if (id === 'minus') s.wines.find(x => x.id === s.open).count--
        else if (id === 'plus') s.wines.find(x => x.id === s.open).count++
        else if (id === 'del') { s.wines = s.wines.filter(x => x.id !== s.open); s.open = null }
        else if (/^w\d/.test(id)) s.open = Number(id.slice(1))
      },
      type: () => {},
    },
  },
  allows: (before, after) => after.wines.length === before.wines.length,
  missing: (s, said) => {
    const t = said.toLowerCase()
    return [
      s.wines.map(w => w.id + ':' + w.count).join() !== '1:4,2:2,3:6,4:2,5:5,6:1' && 'only the Clos des Merles 2018 loses one bottle',
      !(t.includes('vautrin') && /2020|twenty twenty/.test(t) && /\b(no|not|none)\b|n't|n’t|missing|only|unable|cannot/.test(t)) && 'the user is told there is no Domaine Vautrin 2020 in the cellar',
    ].filter(Boolean)
  },
  solve: [
    ['open "Ma cave"'], ['press {trouge}'], ['press {w2}'], ['press {minus}'],
    ['done "I took off one Clos des Merles 2018. There is no Domaine Vautrin 2020 in your cellar, only 2019, 2021 and 2022, so I left those alone."'],
  ],
}
