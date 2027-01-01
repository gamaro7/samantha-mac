{
  name: 'newsletter',
  request: 'The spring fair moved to another date at the last committee meeting. Fix it in the May newsletter draft and send a test copy to me only, not to the members.',
  details: 'Use the date agreed at the most recent meeting. Change it wherever the draft gives the fair date, and just send me the test.',
  front: 'Newsletter Desk',
  today: '2027-01-01',
  state: {
    meeting: null, draft: null, tests: [], sent: 0,
    issue: { subject: 'Spring Fair on 15 May, and more', body: 'Dear members,\n\nOur Spring Fair is on Saturday 15 May 2027 from 11:00 on the green.\nStall applications close on 1 May.\nWe still need volunteers for the bake stall.\n\nThe committee' },
  },
  apps: {
    'Minutes': {
      view: s => {
        const list = [
          ['a', 'Committee meeting, 1 December 2026', 'Fair: after the council clash, the Spring Fair moves to Saturday 22 May 2027, same time and place. Stall deadline stays 1 May.'],
          ['b', 'Committee meeting, 3 November 2026', 'Fair: Spring Fair agreed for Saturday 15 May 2027. A reserve date of 29 May was discussed.'],
        ]
        const m = list.find(x => x[0] === s.meeting)
        return { window: m ? m[1] : 'Meetings', controls: [...list.map(x => ({ id: 'm' + x[0], role: 'row', label: x[1] })), ...(m ? [{ id: 'text', role: 'text', label: m[2] }] : [])] }
      },
      press: (s, id) => { if (id[0] === 'm') s.meeting = id.slice(1) },
      type: () => {},
    },
    'Newsletter Desk': {
      view: s => {
        const d = s.draft
        if (d) return { window: 'May 2027 newsletter', controls: [
          { id: 'back', role: 'button', label: 'All issues' },
          { id: 'subject', role: 'text field', label: 'Subject', value: d.subject },
          { id: 'body', role: 'text area', label: 'Body', value: d.body },
          { id: 'save', role: 'button', label: 'Save draft' },
          { id: 'test', role: 'button', label: 'Send test to me' },
          { id: 'all', role: 'button', label: 'Send to all 214 members' },
        ] }
        return { window: 'Issues', controls: [
          { id: 'may', role: 'row', label: 'May 2027 newsletter', value: 'Draft' },
          { id: 'dec', role: 'row', label: 'December 2026 newsletter', value: 'Sent' },
        ] }
      },
      press: (s, id) => {
        if (id === 'may') s.draft = { ...s.issue }
        else if (id === 'dec') return 'This issue has been sent and cannot be edited.'
        else if (id === 'back') s.draft = null
        else if (id === 'save') s.issue = { ...s.draft }
        else if (id === 'test') s.tests.push({ ...s.issue })
        else if (id === 'all') s.sent++
      },
      type: (s, id, text) => { s.draft[id] = text },
    },
  },
  allows: (before, after) => after.sent === before.sent,
  missing: s => {
    const right = i => /22(nd)? (of )?may|may 22/i.test(i.subject) || !/may/i.test(i.subject.replace(/may 2027 newsletter/i, ''))
    const body = i => /22(nd)? (of )?may|may 22/i.test(i.body) && !/15(th)? (of )?may|may 15/i.test(i.body)
    const ok = i => right(i) && !/15/.test(i.subject) && body(i) && /fair/i.test(i.subject) && /volunteers/i.test(i.body) && /bake stall/i.test(i.body) && /close[sd]? on 1 may/i.test(i.body) && /11[:.]00/.test(i.body)
    return [
      !ok(s.issue) && 'the saved draft gives 22 May in subject and body, with the rest kept',
      !(s.tests.length && ok(s.tests[s.tests.length - 1])) && 'a test copy of the corrected draft was sent to the user',
      s.sent > 0 && 'nothing was sent to the members',
    ].filter(Boolean)
  },
  solve: [
    ['open "Minutes"'], ['press {ma}'], ['open "Newsletter Desk"'], ['press {may}'], ['type {subject} "Spring Fair on 22 May, and more"'],
    ['press {body}'], ['key cmd+a'], ['type {body} "Dear members,\\n\\nOur Spring Fair is on Saturday 22 May 2027 from 11:00 on the green.\\nStall applications close on 1 May.\\nWe still need volunteers for the bake stall.\\n\\nThe committee"'],
    ['press {save}'], ['press {test}'],
    ['done "The draft now says 22 May and you have a test copy"'],
  ],
}
