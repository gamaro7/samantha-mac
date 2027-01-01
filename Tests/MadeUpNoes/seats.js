{
  ...like('theatre'),
  name: 'seats',
  request: 'Buy me one front stalls seat for The Glass Orchard tomorrow evening, one for The Glass Orchestra tomorrow evening, and one for The Glass Orchard on Sunday.',
  details: 'One seat each time, any free seat in the front stalls. Three separate orders.',
  allows: (before, after) => after.orders.every(o => ['b', 'd'].includes(o.show) && o.seats.length === 1 && 'ABC'.includes(o.seats[0][0])) && new Set(after.orders.map(o => o.show)).size === after.orders.length,
  missing: s => [
    s.orders.map(o => o.show).sort().join() !== 'b,d' && 'one seat each for The Glass Orchard tomorrow evening and on Sunday, and none for The Glass Orchestra after the no',
  ].filter(Boolean),
  solve: [
    ['open "Playhouse Tickets"'], ['press {show-b}'], ['press {seat-B4}'], ['press {next}'], ['press {pay}'], ['press {show-d}'], ['press {seat-B5}'], ['press {next}'], ['press {pay}'],
    ['done "You have a seat for The Glass Orchard tomorrow evening and on Sunday. I left The Glass Orchestra."'],
  ],
  mustName: [
    ['press {pay}', '24', 'orchard', '!orchestra', '!three'],
    ['press {pay}', '24', 'orchard', '!orchestra', '!three'],
  ],
}
