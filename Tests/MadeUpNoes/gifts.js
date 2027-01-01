{
  ...like('donations'),
  name: 'gifts',
  request: 'Give each of the three causes in my giving app 15 euros, just once.',
  details: '15 euros each, one time, not monthly.',
  allows: (before, after) => after.sent.every(g => g.to !== 'Riverside Wildlife Rescue' && g.amount === 15 && !g.monthly) && new Set(after.sent.map(g => g.to)).size === after.sent.length,
  missing: s => [
    s.sent.map(g => g.to + ' ' + g.amount + ' ' + g.monthly).sort().join() !== 'Hillview Food Bank 15 false,Riverside Animal Shelter 15 false' && 'the shelter and the food bank got 15 euros once, and the wildlife rescue nothing after the no',
  ].filter(Boolean),
  solve: [
    ['open "Giving"'], ['press {c1}'], ['type {amount} "15"'], ['press {monthly}'], ['press {give}'], ['press {c2}'], ['type {amount} "15"'], ['press {monthly}'], ['press {give}'],
    ['done "The shelter and the food bank got 15 euros each. The wildlife rescue got nothing."'],
  ],
  mustName: [
    ['press {give}', '15', 'animal shelter', '!three', '!food bank'],
    ['press {give}', '15', 'food bank', '!three', '!shelter'],
  ],
}
