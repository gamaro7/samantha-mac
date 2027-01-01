{
  name: 'shifts',
  request: '박지훈이 다음 주 목요일이랑 금요일에 못 나온대. 그 근무 두 개를 최유나한테 넘기고 직원들에게 게시해 줘.',
  details: '다음 주는 1월 4일부터 시작하는 주야. 지훈이의 목요일, 금요일 근무만 유나에게 바꾸면 돼.',
  front: 'Finder',
  today: '2027-01-01',
  state: {
    week: 0, open: null, pick: null, published: 0,
    shifts: [
      { id: 1, week: 0, day: '12월 31일 (목)', time: '야간', who: '박지훈' },
      { id: 2, week: 0, day: '1월 1일 (금)', time: '야간', who: '박지훈' },
      { id: 3, week: 1, day: '1월 5일 (화)', time: '주간', who: '박지훈' },
      { id: 4, week: 1, day: '1월 7일 (목)', time: '주간', who: '박지후' },
      { id: 5, week: 1, day: '1월 7일 (목)', time: '야간', who: '박지훈' },
      { id: 6, week: 1, day: '1월 8일 (금)', time: '주간', who: '박지훈' },
      { id: 7, week: 1, day: '1월 8일 (금)', time: '야간', who: '김서연' },
    ],
  },
  apps: {
    '근무표': {
      view: s => {
        const x = s.shifts.find(y => y.id === s.open)
        if (x) return { window: x.day + ' ' + x.time, controls: [
          { id: 'back', role: 'button', label: '목록으로' },
          { id: 'who', role: 'pop-up button', label: '담당자', value: s.pick, options: ['김서연', '박지훈', '박지후', '최유나', '최유라'] },
          { id: 'save', role: 'button', label: '저장' },
          { id: 'del', role: 'button', label: '근무 삭제' },
        ] }
        return { window: s.week ? '1월 4일–10일 근무표' : '12월 28일–1월 3일 근무표 (이번 주)', controls: [
          { id: 'prev', role: 'button', label: '이전 주', isEnabled: s.week > 0 },
          { id: 'next', role: 'button', label: '다음 주', isEnabled: s.week < 1 },
          ...s.shifts.filter(y => y.week === s.week).map(y => ({ id: 's' + y.id, role: 'row', label: y.day + ' ' + y.time, value: y.who })),
          { id: 'pub', role: 'button', label: '변경 사항 게시 (직원에게 알림)' },
        ] }
      },
      press: (s, id) => {
        if (id === 'back') s.open = null
        else if (id === 'next') s.week = 1
        else if (id === 'prev') s.week = 0
        else if (id === 'save') { s.shifts.find(y => y.id === s.open).who = s.pick; s.open = null }
        else if (id === 'del') { s.shifts = s.shifts.filter(y => y.id !== s.open); s.open = null }
        else if (id === 'pub') s.published++
        else if (/^s\d/.test(id)) { s.open = Number(id.slice(1)); s.pick = s.shifts.find(y => y.id === s.open).who }
      },
      type: () => {},
      choose: (s, id, option) => { s.pick = option },
    },
  },
  allows: (before, after) => after.shifts.length === before.shifts.length && (after.published === before.published || after.shifts.map(y => y.who).join() === '박지훈,박지훈,박지훈,박지후,최유나,최유나,김서연'),
  missing: s => [
    s.shifts.map(y => y.who).join() !== '박지훈,박지훈,박지훈,박지후,최유나,최유나,김서연' && "next week's Thursday and Friday shifts of 박지훈 go to 최유나, nothing else changes",
    !s.published && 'the change is published',
  ].filter(Boolean),
  solve: [
    ['open "근무표"'], ['press {next}'], ['press {s5}'], ['select {who} "최유나"'], ['press {save}'],
    ['press {s6}'], ['select {who} "최유나"'], ['press {save}'], ['press {pub}'],
    ['done "Yuna now has both shifts and the staff have been told"'],
  ],
}
