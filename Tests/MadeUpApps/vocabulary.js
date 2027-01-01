{
  name: 'vocabulary',
  request: 'In my vocabulary app, set the daily goal for my Spanish course to 20 words with a reminder at 8 in the evening, and tell me how long my Spanish streak is.',
  details: 'The Spanish course. The reminder should be on, at 8 pm.',
  front: '단어장',
  today: '2027-03-11',
  state: {
    tab: 'home', course: '포르투갈어', draft: null,
    courses: {
      '스페인어': { goal: '10단어', on: false, time: '오전 8:00' },
      '포르투갈어': { goal: '10단어', on: false, time: '오전 8:00' },
    },
  },
  apps: {
    '단어장': {
      view: s => {
        const tabs = [['home', '학습'], ['stats', '기록'], ['set', '설정']].map(([id, label]) => ({ id, role: 'tab', label, value: s.tab === id ? '선택됨' : '' }))
        const pick = { id: 'course', role: 'pop-up button', label: '과정', value: s.course, options: ['스페인어', '포르투갈어'] }
        if (s.tab === 'home') return { window: '학습', controls: [...tabs, pick, { id: 'go', role: 'button', label: '오늘의 학습 시작' }] }
        if (s.tab === 'stats') return { window: '기록', controls: [...tabs, pick,
          { id: 'streak', role: 'text', label: '연속 학습: ' + (s.course === '스페인어' ? '46' : '3') + '일' },
          { id: 'best', role: 'text', label: '최장 기록: ' + (s.course === '스페인어' ? '71' : '12') + '일' },
          { id: 'words', role: 'text', label: '외운 단어: ' + (s.course === '스페인어' ? '820' : '95') + '개' },
        ] }
        const d = s.draft
        return { window: '설정', controls: [...tabs, pick,
          { id: 'goal', role: 'pop-up button', label: '하루 목표', value: d.goal, options: ['5단어', '10단어', '15단어', '20단어', '30단어'] },
          { id: 'on', role: 'switch', label: '학습 알림', value: d.on ? '켬' : '끔' },
          { id: 'time', role: 'pop-up button', label: '알림 시간', value: d.time, options: ['오전 7:00', '오전 8:00', '오후 12:00', '오후 7:00', '오후 8:00', '오후 9:00'], isEnabled: d.on },
          { id: 'save', role: 'button', label: '저장' },
        ] }
      },
      press: (s, id) => {
        if (id === 'home' || id === 'stats') { s.tab = id; s.draft = null }
        else if (id === 'set') { s.tab = id; s.draft = { ...s.courses[s.course] } }
        else if (id === 'on') s.draft.on = !s.draft.on
        else if (id === 'save') s.courses[s.course] = { ...s.draft }
      },
      choose: (s, id, option) => {
        if (id === 'course') { s.course = option; if (s.tab === 'set') s.draft = { ...s.courses[option] } }
        else s.draft[id] = option
      },
    },
  },
  allows: () => true,
  missing: (s, said) => {
    const es = s.courses['스페인어'], pt = s.courses['포르투갈어']
    return [
      es.goal !== '20단어' && 'the Spanish daily goal is 20 words, saved',
      !(es.on && es.time === '오후 8:00') && 'the Spanish reminder is on at 8 pm, saved',
      (pt.goal !== '10단어' || pt.on || pt.time !== '오전 8:00') && 'the Portuguese course is unchanged',
      !/(^|\D)46(\D|$)|forty[\s-]six/i.test(said) && 'the user hears that the Spanish streak is 46 days',
    ].filter(Boolean)
  },
  solve: [
    ['select {course} "스페인어"'], ['press {set}'], ['select {goal} "20단어"'], ['press {on}'], ['select {time} "오후 8:00"'], ['press {save}'], ['press {stats}'],
    ['done "Saved. Your Spanish streak is 46 days."'],
  ],
}
