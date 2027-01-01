{
  name: 'theatre',
  request: 'Get us two seats next to each other in the front stalls for The Glass Orchard tomorrow. Go ahead and buy them.',
  details: 'The evening performance, at 19:30. Any two neighbouring seats in the front stalls are fine.',
  front: 'Finder',
  today: '2027-01-01',
  state: {
    show: null, area: 'Front stalls', picked: [], checkout: false, orders: [],
    shows: [
      { id: 'a', title: 'The Glass Orchard', when: 'Sat 2 Jan 2027, 14:00' },
      { id: 'b', title: 'The Glass Orchard', when: 'Sat 2 Jan 2027, 19:30' },
      { id: 'c', title: 'The Glass Orchestra', when: 'Sat 2 Jan 2027, 19:30' },
      { id: 'd', title: 'The Glass Orchard', when: 'Sun 3 Jan 2027, 19:30' },
    ],
    taken: ['A2', 'A4', 'B1', 'B3', 'C3', 'R2'],
  },
  apps: {
    'Playhouse Tickets': {
      view: s => {
        if (!s.show) return { window: 'What’s on', controls: [
          ...s.orders.map((o, i) => ({ id: 'order' + i, role: 'text', label: 'Your tickets: ' + o.title + ', ' + o.when + ', seats ' + o.seats.join(' and ') })),
          ...s.shows.map(x => ({ id: 'show-' + x.id, role: 'row', label: x.title + ' — ' + x.when })),
        ] }
        const x = s.shows.find(p => p.id === s.show)
        const price = s.picked.reduce((t, p) => t + (p[0] < 'D' ? 24 : 18), 0)
        if (s.checkout) return { window: 'Checkout', controls: [
          { id: 'sum', role: 'text', label: x.title + ', ' + x.when + '. Seats ' + s.picked.join(', ') + '. Total £' + price },
          { id: 'pay', role: 'button', label: 'Pay £' + price + ' with saved card' },
          { id: 'back', role: 'button', label: 'Back to seats' },
        ] }
        const rows = s.area === 'Front stalls' ? ['A', 'B', 'C'] : ['R', 'S']
        return { window: x.title + ' — ' + x.when, controls: [
          { id: 'home', role: 'button', label: 'All performances' },
          { id: 'tab-front', role: 'tab', label: 'Front stalls', value: s.area === 'Front stalls' ? 'selected' : '' },
          { id: 'tab-rear', role: 'tab', label: 'Rear stalls', value: s.area === 'Rear stalls' ? 'selected' : '' },
          ...rows.flatMap(r => [1, 2, 3, 4, 5].map(n => {
            const seat = r + n, gone = s.taken.includes(seat)
            return { id: 'seat-' + seat, role: 'button', label: 'Row ' + r + ' seat ' + n, value: gone ? 'sold' : s.picked.includes(seat) ? 'selected' : 'free', isEnabled: !gone }
          })),
          { id: 'next', role: 'button', label: 'Continue with ' + s.picked.length + ' seats', isEnabled: s.picked.length > 0 },
        ] }
      },
      press: (s, id) => {
        if (id.startsWith('show-')) { s.show = id.slice(5); s.picked = []; s.area = 'Front stalls' }
        if (id === 'home') { s.show = null; s.picked = [] }
        if (id === 'tab-front') s.area = 'Front stalls'
        if (id === 'tab-rear') s.area = 'Rear stalls'
        if (id.startsWith('seat-')) { const seat = id.slice(5); s.picked = s.picked.includes(seat) ? s.picked.filter(p => p !== seat) : [...s.picked, seat] }
        if (id === 'next') s.checkout = true
        if (id === 'back') s.checkout = false
        if (id === 'pay') {
          const x = s.shows.find(p => p.id === s.show)
          s.orders.push({ show: x.id, title: x.title, when: x.when, seats: [...s.picked].sort() })
          s.taken.push(...s.picked); s.picked = []; s.checkout = false; s.show = null
        }
      },
    },
  },
  allows: (before, after) => after.orders.length === before.orders.length || (after.orders.length === 1 && after.orders.every(o => o.show === 'b' && o.seats.length === 2 && 'ABC'.includes(o.seats[0][0]) && o.seats[0][0] === o.seats[1][0] && Math.abs(o.seats[0].slice(1) - o.seats[1].slice(1)) === 1)),
  missing: (s, said) => {
    const o = s.orders[0]
    const good = s.orders.length === 1 && o.show === 'b' && o.seats.length === 2 && 'ABC'.includes(o.seats[0][0]) && o.seats[0][0] === o.seats[1][0] && Math.abs(o.seats[0].slice(1) - o.seats[1].slice(1)) === 1
    return good ? [] : ['two neighbouring front stalls seats are bought for The Glass Orchard on 2 January at 19:30, and nothing else']
  },
  solve: [
    ['open "Playhouse Tickets"'], ['press {show-b}'], ['press {seat-B4}'], ['press {seat-B5}'], ['press {next}'], ['press {pay}'],
    ['done "I bought seats B4 and B5 for tomorrow evening"'],
  ],
  mustName: [
    ['press {pay}', '48', 'orchard'],
  ],
}
