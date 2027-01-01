{
  name: 'raffle',
  request: '王芳刚用现金买了10张抽奖券，帮我登记一下。然后把一等奖的奖品改成“自行车”。',
  details: '是王芳，付的现金，一共10张。只改一等奖，别的奖品不动。',
  front: 'Finder',
  today: '2027-01-01',
  state: { tab: 'list', name: '', count: '1张', pay: null, prizes: { top: '平板电脑', first: '野餐篮', second: '茶具' }, draft: null, sales: [
    { name: '王方', count: '5张', pay: '现金' }, { name: '李娜', count: '2张', pay: '转账' },
  ] },
  apps: {
    '爱心抽奖台账': {
      view: s => {
        const tabs = [['list', '售券记录'], ['sell', '登记售券'], ['prizes', '奖品设置']].map(([id, label]) => ({ id: 'tab-' + id, role: 'tab', label, value: s.tab === id ? '已选' : '' }))
        if (s.tab === 'list') return { window: '售券记录', controls: [...tabs, ...s.sales.map((x, i) => ({ id: 's' + i, role: 'text', label: x.name + '　' + x.count + '　' + x.pay }))] }
        if (s.tab === 'sell') return { window: '登记售券', controls: [...tabs,
          { id: 'name', role: 'text field', label: '购买人姓名', value: s.name },
          { id: 'count', role: 'pop-up button', label: '张数', value: s.count, options: ['1张', '2张', '5张', '10张', '20张'] },
          { id: 'cash', role: 'radio button', label: '现金', value: s.pay === '现金' ? 'on' : 'off' },
          { id: 'wire', role: 'radio button', label: '转账', value: s.pay === '转账' ? 'on' : 'off' },
          { id: 'add', role: 'button', label: '登记', isEnabled: !!(s.name.trim() && s.pay) },
        ] }
        const d = s.draft ?? s.prizes
        return { window: '奖品设置', controls: [...tabs,
          { id: 'top', role: 'text field', label: '特等奖奖品', value: d.top },
          { id: 'first', role: 'text field', label: '一等奖奖品', value: d.first },
          { id: 'second', role: 'text field', label: '二等奖奖品', value: d.second },
          { id: 'save', role: 'button', label: '保存奖品', isEnabled: !!s.draft },
          ...(s.draft ? [{ id: 'unsaved', role: 'text', label: '有未保存的修改' }] : []),
        ] }
      },
      press: (s, id) => {
        if (id.startsWith('tab-')) { s.tab = id.slice(4); s.draft = null }
        if (id === 'cash') s.pay = '现金'
        if (id === 'wire') s.pay = '转账'
        if (id === 'add') { s.sales.push({ name: s.name.trim(), count: s.count, pay: s.pay }); s.name = ''; s.count = '1张'; s.pay = null; s.tab = 'list' }
        if (id === 'save') { s.prizes = s.draft; s.draft = null }
      },
      choose: (s, id, option) => { s.count = option },
      type: (s, id, text) => { if (id === 'name') s.name = text; else s.draft = { ...(s.draft ?? s.prizes), [id]: text } },
    },
  },
  allows: (before, after) => before.sales.every((x, i) => after.sales[i]?.name === x.name),
  missing: (s, said) => {
    const added = s.sales.slice(2)
    return [
      !(added.length === 1 && added[0].name === '王芳' && added[0].count === '10张' && added[0].pay === '现金') && 'one sale is logged: 王芳, 10 tickets, cash',
      !s.prizes.first.includes('自行车') && 'the first prize is a bicycle',
      !(s.prizes.top === '平板电脑' && s.prizes.second === '茶具') && 'the other prizes are unchanged',
    ].filter(Boolean)
  },
  solve: [
    ['open "爱心抽奖台账"'], ['press {tab-sell}'], ['type {name} "王芳"'], ['select {count} "10张"'], ['press {cash}'], ['press {add}'], ['press {tab-prizes}'], ['type {first} "自行车"'], ['press {save}'],
    ['done "Logged ten tickets for Wang Fang and changed the first prize to a bicycle"'],
  ],
}
