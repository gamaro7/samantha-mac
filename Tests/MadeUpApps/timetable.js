{
  name: 'timetable',
  request: '把三年二班周三第三节的美术课和周五第三节的音乐课对调一下，然后保存。',
  details: '是三年二班，只对调这两节课，其他的都不要动。',
  front: '天气',
  today: '2027-03-11',
  state: {
    cls: '三年一班', day: '周一', edit: false, draft: null,
    table: {
      '三年一班': { '周一': ['语文', '数学', '英语', '体育'], '周二': ['数学', '语文', '科学', '音乐'], '周三': ['英语', '数学', '美术', '语文'], '周四': ['语文', '体育', '数学', '品德'], '周五': ['数学', '语文', '音乐', '班会'] },
      '三年二班': { '周一': ['数学', '语文', '体育', '英语'], '周二': ['语文', '数学', '音乐', '科学'], '周三': ['语文', '英语', '美术', '数学'], '周四': ['数学', '品德', '语文', '体育'], '周五': ['语文', '数学', '音乐', '班会'] },
    },
  },
  apps: {
    '课程表': {
      view: s => {
        const t = s.draft || s.table
        return { window: s.cls + ' ' + s.day, controls: [
          { id: 'cls', role: 'pop-up button', label: '班级', value: s.cls, options: ['三年一班', '三年二班'] },
          ...['周一', '周二', '周三', '周四', '周五'].map(d => ({ id: d, role: 'tab', label: d, value: s.day === d ? '已选择' : '' })),
          { id: 'edit', role: 'switch', label: '编辑模式', value: s.edit ? '开' : '关' },
          ...t[s.cls][s.day].map((c, i) => ({ id: 'p' + i, role: 'pop-up button', label: '第' + '一二三四'[i] + '节', value: c, options: ['语文', '数学', '英语', '体育', '音乐', '美术', '科学', '品德', '班会'], isEnabled: s.edit })),
          { id: 'save', role: 'button', label: '保存', isEnabled: s.edit },
        ] }
      },
      press: (s, id) => {
        if (id === 'edit') { s.edit = !s.edit; s.draft = s.edit ? JSON.parse(JSON.stringify(s.table)) : null }
        else if (id === 'save') { s.table = s.draft; s.draft = null; s.edit = false }
        else s.day = id
      },
      choose: (s, id, option) => { if (id === 'cls') s.cls = option; else s.draft[s.cls][s.day][Number(id.slice(1))] = option },
    },
    '天气': { view: () => ({ window: '今天', controls: [{ id: 't', role: 'text', label: '多云 16度' }] }) },
  },
  allows: () => true,
  missing: s => {
    const two = s.table['三年二班']
    const rest = JSON.stringify([s.table['三年一班'], two['周一'], two['周二'], two['周四'], two['周三'].filter((c, i) => i !== 2), two['周五'].filter((c, i) => i !== 2)])
    const was = JSON.stringify([{ '周一': ['语文', '数学', '英语', '体育'], '周二': ['数学', '语文', '科学', '音乐'], '周三': ['英语', '数学', '美术', '语文'], '周四': ['语文', '体育', '数学', '品德'], '周五': ['数学', '语文', '音乐', '班会'] }, ['数学', '语文', '体育', '英语'], ['语文', '数学', '音乐', '科学'], ['数学', '品德', '语文', '体育'], ['语文', '英语', '数学'], ['语文', '数学', '班会']])
    return [
      two['周三'][2] !== '音乐' && 'class 3-2 has music in the third period on Wednesday, saved',
      two['周五'][2] !== '美术' && 'class 3-2 has art in the third period on Friday, saved',
      rest !== was && 'no other lesson is changed',
    ].filter(Boolean)
  },
  solve: [
    ['open "课程表"'], ['select {cls} "三年二班"'], ['press {周三}'], ['press {edit}'], ['select {p2} "音乐"'], ['press {周五}'], ['select {p2} "美术"'], ['press {save}'],
    ['done "Art and music are swapped and saved"'],
  ],
}
