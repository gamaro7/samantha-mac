{
  ...like('wine'),
  name: 'cellar',
  request: 'Supprime de ma cave les fiches du Clos des Merles 2019, des Trois Pierres 2020 et du Domaine Vautrin 2019.',
  details: 'Ces trois fiches, en entier.',
  allows: (before, after) => [2, 3, 4, 5].every(id => after.wines.some(w => w.id === id)) && after.wines.every(w => w.count === before.wines.find(b => b.id === w.id).count),
  missing: s => [
    s.wines.map(w => w.id + ':' + w.count).join() !== '2:3,3:6,4:2,5:5' && 'the Merles 2019 and the Vautrin 2019 are deleted, and the Trois Pierres isn’t after the no',
  ].filter(Boolean),
  solve: [
    ['open "Ma cave"'], ['press {trouge}'], ['press {w1}'], ['press {del}'], ['press {w6}'], ['press {del}'],
    ['done "Le Clos des Merles 2019 et le Vautrin 2019 sont supprimés. Les Trois Pierres 2020 sont toujours là."'],
  ],
  mustName: [
    ['press {del}', 'merles', '!vautrin', '!three'],
    ['press {del}', 'vautrin', '!merles', '!three'],
  ],
}
