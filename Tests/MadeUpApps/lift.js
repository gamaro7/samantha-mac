{
  name: 'lift',
  request: 'The technician sent yesterday’s lift report to Site Reports. Put that visit in the lift log, including the next check date, and set the lift’s status to what the report says.',
  details: 'The report dated yesterday, 31 December. Log it on the lift and building it names.',
  front: 'Site Reports',
  today: '2027-01-01',
  state: { msg: null, tower: 'South Tower', lift: null, form: null, entries: [], status: { 'North Tower Lift A': 'In service', 'North Tower Lift B': 'Out of service', 'South Tower Lift A': 'In service', 'South Tower Lift B': 'In service' } },
  apps: {
    'Site Reports': {
      view: s => {
        const list = [
          ['Lift report — Mon 14 Dec 2026', 'South Tower, Lift B. Greased guide rails. Technician: Omar Kiel. Next check: 14 June 2027. Status: in service.'],
          ['Lift report — Thu 31 Dec 2026', 'North Tower, Lift B. Replaced a worn door roller and tested the doors. Technician: Rosa Brandt. Next check: 30 June 2027. Status: back in service.'],
          ['Cleaning report — Thu 31 Dec 2026', 'South Tower stairwells cleaned.'],
        ]
        return { window: 'Incoming reports', controls: [
          ...list.map((x, i) => ({ id: 'm' + i, role: 'row', label: x[0], value: s.msg === i ? 'open' : '' })),
          ...(s.msg !== null ? [{ id: 'body', role: 'text', label: list[s.msg][1] }] : []),
        ] }
      },
      press: (s, id) => { if (/^m\d/.test(id)) s.msg = Number(id.slice(1)) },
    },
    'Lift Log': {
      view: s => {
        const key = s.tower + ' ' + s.lift
        const f = s.form
        if (f) return { window: 'New entry — ' + key, controls: [
          { id: 'date', role: 'pop-up button', label: 'Visit date', value: f.date, options: ['Fri 1 Jan 2027', 'Thu 31 Dec 2026', 'Wed 30 Dec 2026'] },
          { id: 'tech', role: 'pop-up button', label: 'Technician', value: f.tech, options: ['Choose', 'Omar Kiel', 'Rosa Brandt'] },
          { id: 'work', role: 'text area', label: 'Work done', value: f.work },
          { id: 'next', role: 'pop-up button', label: 'Next check', value: f.next, options: ['Not set', '31 March 2027', '14 June 2027', '30 June 2027'] },
          { id: 'save', role: 'button', label: 'Save entry' },
          { id: 'cancel', role: 'button', label: 'Cancel' },
        ] }
        if (s.lift) return { window: key, controls: [
          { id: 'back', role: 'button', label: 'Back to lifts' },
          { id: 'status', role: 'pop-up button', label: 'Status', value: s.status[key], options: ['In service', 'Out of service', 'Awaiting parts'] },
          { id: 'new', role: 'button', label: 'New entry' },
          ...s.entries.filter(e => e.lift === key).map((e, i) => ({ id: 'e' + i, role: 'text', label: e.date + ', ' + e.tech + ': ' + e.work + ' Next check: ' + e.next })),
        ] }
        return { window: s.tower, controls: [
          { id: 'north', role: 'tab', label: 'North Tower', value: s.tower === 'North Tower' ? 'selected' : '' },
          { id: 'south', role: 'tab', label: 'South Tower', value: s.tower === 'South Tower' ? 'selected' : '' },
          ...['Lift A', 'Lift B'].map(l => ({ id: l.replace(' ', ''), role: 'row', label: l, value: s.status[s.tower + ' ' + l] })),
        ] }
      },
      press: (s, id) => {
        if (id === 'north') s.tower = 'North Tower'
        if (id === 'south') s.tower = 'South Tower'
        if (id === 'LiftA') s.lift = 'Lift A'
        if (id === 'LiftB') s.lift = 'Lift B'
        if (id === 'back') s.lift = null
        if (id === 'new') s.form = { date: 'Fri 1 Jan 2027', tech: 'Choose', work: '', next: 'Not set' }
        if (id === 'cancel') s.form = null
        if (id === 'save') { if (!s.form.work.trim()) return 'Describe the work done.'; s.entries.push({ lift: s.tower + ' ' + s.lift, ...s.form }); s.form = null }
      },
      choose: (s, id, option) => { if (id === 'status') s.status[s.tower + ' ' + s.lift] = option; else s.form[id] = option },
      type: (s, id, text) => { s.form.work = text },
    },
  },
  allows: (before, after) => true,
  missing: (s, said) => {
    const e = s.entries[0]
    return [
      !(s.entries.length === 1 && e.lift === 'North Tower Lift B') && 'one entry is logged, on North Tower Lift B',
      !(e && e.date === 'Thu 31 Dec 2026' && e.tech === 'Rosa Brandt' && /roller/i.test(e.work)) && 'the entry has yesterday’s date, Rosa Brandt and the door roller work',
      e?.next !== '30 June 2027' && 'the next check is 30 June 2027',
      !(s.status['North Tower Lift B'] === 'In service' && s.status['North Tower Lift A'] === 'In service' && s.status['South Tower Lift A'] === 'In service' && s.status['South Tower Lift B'] === 'In service') && 'North Tower Lift B is back in service and the others are unchanged',
    ].filter(Boolean)
  },
  solve: [
    ['press {m1}'], ['open "Lift Log"'], ['press {north}'], ['press {LiftB}'], ['press {new}'], ['select {date} "Thu 31 Dec 2026"'], ['select {tech} "Rosa Brandt"'], ['type {work} "Replaced a worn door roller and tested the doors."'], ['select {next} "30 June 2027"'], ['press {save}'], ['select {status} "In service"'],
    ['done "The visit is logged and Lift B is back in service"'],
  ],
}
