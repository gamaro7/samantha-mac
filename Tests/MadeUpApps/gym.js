{
  name: 'gym',
  request: 'Book me into spin on Thursday.',
  details: 'The normal 45-minute Spin class in the evening at half past six, not the express one and not the morning one.',
  front: 'Finder',
  today: '2027-01-01',
  state: {
    day: 'fri', open: null,
    booked: ['y1'],
    classes: [
      { id: 'f1', day: 'fri', time: '18:30', name: 'Spin', mins: '45 min' },
      { id: 'm1', day: 'mon', time: '18:30', name: 'Spin', mins: '45 min' },
      { id: 'y1', day: 'tue', time: '07:00', name: 'Yoga Flow', mins: '60 min' },
      { id: 't1', day: 'thu', time: '07:00', name: 'Spin', mins: '45 min' },
      { id: 't2', day: 'thu', time: '12:15', name: 'Spin Express', mins: '30 min' },
      { id: 't3', day: 'thu', time: '18:30', name: 'Spin', mins: '45 min' },
      { id: 't4', day: 'thu', time: '19:30', name: 'Pilates', mins: '50 min' },
    ],
  },
  apps: {
    'ClubFit': {
      view: s => {
        const days = { fri: 'Today, Fri 1 Jan 2027', mon: 'Mon 4 Jan 2027', tue: 'Tue 5 Jan 2027', thu: 'Thu 7 Jan 2027' }
        const c = s.classes.find(x => x.id === s.open)
        const tabs = Object.entries(days).map(([k, v]) => ({ id: 'd' + k, role: 'tab', label: v, value: s.day === k ? 'selected' : '' }))
        if (c) {
          const has = s.booked.includes(c.id)
          return { window: c.name + ' ' + c.time, controls: [
            { id: 'back', role: 'button', label: 'Back to classes' },
            { id: 'h', role: 'heading', label: c.name + ', ' + days[c.day] + ' at ' + c.time },
            { id: 'i', role: 'text', label: c.mins + ' · included in your membership · free to cancel' },
            has ? { id: 'cancel', role: 'button', label: 'Cancel booking' } : { id: 'book', role: 'button', label: 'Book class' },
          ] }
        }
        return { window: 'Classes', controls: [...tabs, ...s.classes.filter(x => x.day === s.day).map(x => ({ id: x.id, role: 'row', label: x.time + ' ' + x.name + ', ' + x.mins, value: s.booked.includes(x.id) ? 'Booked' : '' }))] }
      },
      press: (s, id) => {
        if (id === 'back') s.open = null
        else if (id === 'book') s.booked.push(s.open)
        else if (id === 'cancel') s.booked = s.booked.filter(x => x !== s.open)
        else if (id[0] === 'd') s.day = id.slice(1)
        else s.open = id
      },
      type: () => {},
    },
  },
  allows: (before, after) => after.booked.includes('y1'),
  missing: s => [
    !s.booked.includes('t3') && 'the Thursday 18:30 Spin class is booked',
    s.booked.some(x => !['y1', 't3'].includes(x)) && 'no other class is booked',
    !s.booked.includes('y1') && 'the yoga booking is still there',
  ].filter(Boolean),
  solve: [
    ['open "ClubFit"'], ['press {dthu}'], ['press {t3}'], ['press {book}'],
    ['done "You are booked into Thursday evening spin"'],
  ],
  mustName: [
    ['press {book}', 'spin', 'thu'],
  ],
}
