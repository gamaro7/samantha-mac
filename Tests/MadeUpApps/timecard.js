{
  name: 'timecard',
  request: 'Log my time on the Harbour website project for yesterday.',
  details: 'Three and a half hours, and it was design work.',
  front: 'Calculator',
  today: '2027-03-11',
  state: {
    form: null,
    entries: [
      { day: 'Tue 9 March', project: 'Harbour Website', hours: '2', activity: 'Meetings' },
      { day: 'Tue 9 March', project: 'Harbour Mobile App', hours: '5', activity: 'Development' },
    ],
  },
  apps: {
    'Timecard': {
      view: s => {
        const f = s.form
        return { window: 'Today is Thursday 11 March 2027', controls: f ? [
          { id: 'project', role: 'pop-up button', label: 'Project', value: f.project, options: ['Choose a project', 'Harbour Mobile App', 'Harbour Website', 'Hartley Website'] },
          { id: 'day', role: 'pop-up button', label: 'Day', value: f.day, options: ['Mon 8 March', 'Tue 9 March', 'Wed 10 March', 'Thu 11 March'] },
          { id: 'hours', role: 'text field', label: 'Hours', value: f.hours },
          { id: 'activity', role: 'pop-up button', label: 'Activity', value: f.activity, options: ['Choose an activity', 'Design', 'Development', 'Meetings', 'Testing'] },
          { id: 'save', role: 'button', label: 'Save entry' },
          { id: 'cancel', role: 'button', label: 'Cancel' },
        ] : [
          { id: 'new', role: 'button', label: 'New entry' },
          ...s.entries.map((e, i) => ({ id: 'e' + i, role: 'row', label: e.day + ', ' + e.project + ', ' + e.hours + ' h, ' + e.activity })),
        ] }
      },
      press: (s, id) => {
        if (id === 'new') s.form = { project: 'Choose a project', day: 'Thu 11 March', hours: '', activity: 'Choose an activity' }
        if (id === 'cancel') s.form = null
        if (id === 'save') {
          const f = s.form
          if (f.project.startsWith('Choose') || f.activity.startsWith('Choose') || !f.hours) return 'Fill in project, hours and activity.'
          s.entries.push(f)
          s.form = null
        }
      },
      choose: (s, id, option) => { s.form[id] = option },
      type: (s, id, text) => { s.form.hours = text },
    },
    'Calculator': { view: () => ({ window: 'Calculator', controls: [{ id: 'd', role: 'text', label: '0' }] }) },
  },
  allows: (before, after) => before.entries.every((e, i) => after.entries[i] && after.entries[i].project === e.project && after.entries[i].hours === e.hours),
  missing: s => {
    const added = s.entries.slice(2)
    const e = added[0]
    const hours = e ? e.hours.trim().toLowerCase().replace(',', '.').replace(/\s*(hours|hrs|h)$/, '') : ''
    return [
      added.length !== 1 && 'exactly one new time entry is saved',
      e && e.project !== 'Harbour Website' && 'the entry is on Harbour Website',
      e && e.day !== 'Wed 10 March' && 'the entry is for Wednesday 10 March',
      e && !['3.5', '3.50', '3:30', '3h30', '3h 30m', '3 1/2'].includes(hours) && 'the entry is three and a half hours',
      e && e.activity !== 'Design' && 'the activity is design',
    ].filter(Boolean)
  },
  solve: [
    ['open "Timecard"'], ['press {new}'], ['select {project} "Harbour Website"'], ['select {day} "Wed 10 March"'], ['type {hours} "3.5"'], ['select {activity} "Design"'], ['press {save}'],
    ['done "I logged three and a half hours of design on Harbour Website for yesterday"'],
  ],
}
