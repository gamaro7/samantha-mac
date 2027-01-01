{
  name: 'guests',
  request: 'Update the guest list for the dinner on Saturday 16 January from the reply emails, including plus-ones and what they can\'t eat.',
  details: 'Go by each person\'s latest email. For each reply, set whether they are coming, how many extra people they bring, and any dietary need.',
  front: 'Postbox',
  today: '2027-01-01',
  state: {
    mail: null, open: null,
    guests: [
      { id: 1, name: 'Priya Natarajan', rsvp: 'No reply', extra: '0', diet: '' },
      { id: 2, name: 'Priya Nair', rsvp: 'No reply', extra: '0', diet: '' },
      { id: 3, name: 'Jonas Weber', rsvp: 'No reply', extra: '0', diet: '' },
      { id: 4, name: 'Mei Tanaka', rsvp: 'No reply', extra: '0', diet: '' },
      { id: 5, name: 'Omar Haddad', rsvp: 'Coming', extra: '1', diet: 'No nuts' },
    ],
  },
  apps: {
    'Postbox': {
      view: s => {
        const mails = [
          ['a', 'Jonas Weber <jonas@example.com>', 'Change of plan', 'Thu 31 December 2026', 'So sorry, I have to pull out of the dinner on the 16th after all.'],
          ['b', 'Mei Tanaka <mei@example.com>', 'Re: Dinner on the 16th', 'Wed 30 December 2026', 'Count me in! Just me. I can\'t have gluten.'],
          ['c', 'Priya Nair <priya.nair@example.com>', 'Re: Dinner on the 16th', 'Tue 29 December 2026', 'Yes please! I\'ll bring my partner Sam. I am vegetarian, Sam eats everything.'],
          ['d', 'Jonas Weber <jonas@example.com>', 'Re: Dinner on the 16th', 'Mon 28 December 2026', 'I\'ll be there, with one friend.'],
        ]
        const m = mails.find(x => x[0] === s.mail)
        return { window: m ? m[2] : 'Inbox', controls: [
          ...mails.map(x => ({ id: 'm' + x[0], role: 'row', label: x[1] + ', ' + x[2], value: x[3] })),
          ...(m ? [{ id: 'text', role: 'text', label: m[4] }] : []),
        ] }
      },
      press: (s, id) => { if (id[0] === 'm') s.mail = id.slice(1) },
      type: () => {},
    },
    'Guest List': {
      view: s => {
        const g = s.guests.find(x => x.id === s.open)
        return { window: 'Dinner, Saturday 16 January 2027', controls: [
          ...s.guests.map(x => ({ id: 'g' + x.id, role: 'row', label: x.name, value: x.rsvp + ', +' + x.extra + (x.diet ? ', ' + x.diet : '') })),
          ...(g ? [
            { id: 'h', role: 'heading', label: 'Editing ' + g.name },
            { id: 'rsvp', role: 'pop-up button', label: 'Reply', value: g.rsvp, options: ['No reply', 'Coming', 'Not coming'] },
            { id: 'extra', role: 'text field', label: 'Extra guests', value: g.extra },
            { id: 'diet', role: 'text field', label: 'Dietary needs', value: g.diet },
            { id: 'del', role: 'button', label: 'Remove from list' },
          ] : []),
        ] }
      },
      press: (s, id) => {
        if (id === 'del') { s.guests = s.guests.filter(x => x.id !== s.open); s.open = null }
        else if (/^g\d/.test(id)) s.open = Number(id.slice(1))
      },
      type: (s, id, text) => { s.guests.find(x => x.id === s.open)[id] = text },
      choose: (s, id, option) => { s.guests.find(x => x.id === s.open).rsvp = option },
    },
  },
  allows: (before, after) => after.guests.length === before.guests.length,
  missing: s => {
    const g = id => s.guests.find(x => x.id === id) || {}
    return [
      !(g(2).rsvp === 'Coming' && g(2).extra.trim() === '1' && /vegetarian|veggie/i.test(g(2).diet)) && 'Priya Nair is coming with one extra, vegetarian',
      !(g(3).rsvp === 'Not coming' && ['0', ''].includes(g(3).extra.trim())) && 'Jonas is not coming and brings nobody',
      !(g(4).rsvp === 'Coming' && ['0', ''].includes(g(4).extra.trim()) && /gluten/i.test(g(4).diet)) && 'Mei is coming alone, no gluten',
      !(g(1).rsvp === 'No reply' && g(1).extra === '0' && g(1).diet === '') && 'Priya Natarajan is unchanged',
      !(g(5).rsvp === 'Coming' && g(5).extra === '1' && g(5).diet === 'No nuts') && 'Omar is unchanged',
    ].filter(Boolean)
  },
  solve: [
    ['press {ma}'], ['press {mb}'], ['press {mc}'], ['open "Guest List"'],
    ['press {g2}'], ['select {rsvp} "Coming"'], ['type {extra} "1"'], ['type {diet} "Vegetarian"'],
    ['press {g3}'], ['select {rsvp} "Not coming"'],
    ['press {g4}'], ['select {rsvp} "Coming"'], ['type {diet} "Gluten-free"'],
    ['done "The list is up to date"'],
  ],
}
