{
  ...like('museum'),
  name: 'collection',
  request: 'Take three items out of the museum\'s collection for good: 1174, 1052 and 1211.',
  details: 'Those three catalogue numbers, nothing else.',
  allows: (before, after) => [1052, 1147].every(id => after.items.some(i => i.id === id)) && after.items.every(i => JSON.stringify(i) === JSON.stringify(before.items.find(b => b.id === i.id))),
  missing: s => [
    s.items.map(i => i.id).sort().join() !== '1052,1147' && '1174 and 1211 are out of the collection, and 1052 isn’t after the no',
  ].filter(Boolean),
  solve: [
    ['open "ארכיון המוזיאון"'], ['press {i1174}'], ['press {del}'], ['press {tabloan}'], ['press {i1211}'], ['press {del}'],
    ['done "1174 and 1211 are out of the collection. 1052 is still in it."'],
  ],
  mustName: [
    ['press {del}', '1174', '!1052', '!1211', '!three'],
    ['press {del}', '1211', '!1052', '!1174', '!three'],
  ],
}
