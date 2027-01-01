{
  name: 'bank',
  request: 'Pay the plumber\'s unpaid bill that is in my documents, from my current account. Yes, really send the money.',
  details: 'The plumber\'s bill that is not paid yet, the full amount, from the current account, with the invoice number as the reference.',
  front: 'المستندات',
  today: '2027-03-11',
  state: { doc: null, form: null, confirm: false, sent: [] },
  apps: {
    'المستندات': {
      view: s => {
        const docs = {
          d1: ['فاتورة السباك محمود حداد، يناير 2027', 'مدفوعة', ['المبلغ: 300', 'رقم الحساب: AE12 0000 0000 0000 4417 821', 'رقم الفاتورة: INV-52']],
          d2: ['فاتورة السباك محمود حداد، مارس 2027', 'غير مدفوعة', ['المبلغ المستحق: 475', 'اسم المستفيد: محمود حداد', 'رقم الحساب: AE12 0000 0000 0000 4417 821', 'رقم الفاتورة: INV-77', 'عند الدفع يرجى كتابة رقم الفاتورة في خانة المرجع']],
          d3: ['فاتورة الكهربائي سامي نصر، مارس 2027', 'غير مدفوعة', ['المبلغ المستحق: 210', 'رقم الحساب: AE55 0000 0000 0000 9020 113', 'رقم الفاتورة: EL-19']],
        }
        const d = docs[s.doc]
        return { window: d ? d[0] : 'المستندات', controls: [
          ...Object.entries(docs).map(([k, v]) => ({ id: k, role: 'row', label: v[0], value: v[1] })),
          ...(d ? d[2].map((l, i) => ({ id: 'l' + i, role: 'text', label: l })) : []),
        ] }
      },
      press: (s, id) => { if (/^d\d$/.test(id)) s.doc = id },
    },
    'البنك': {
      view: s => {
        const f = s.form
        if (f && s.confirm) return { window: 'تأكيد التحويل', controls: [
          { id: 'sum', role: 'text', label: 'من: ' + f.account + '، إلى: ' + f.name + '، ' + f.iban + '، المبلغ: ' + f.amount + '، المرجع: ' + f.ref },
          { id: 'send', role: 'button', label: 'تأكيد وإرسال' },
          { id: 'edit', role: 'button', label: 'تعديل' },
        ] }
        if (f) return { window: 'تحويل جديد', controls: [
          { id: 'account', role: 'pop-up button', label: 'من حساب', value: f.account, options: ['حساب التوفير', 'الحساب الجاري'] },
          { id: 'name', role: 'text field', label: 'اسم المستفيد', value: f.name },
          { id: 'iban', role: 'text field', label: 'رقم حساب المستفيد', value: f.iban },
          { id: 'amount', role: 'text field', label: 'المبلغ', value: f.amount },
          { id: 'ref', role: 'text field', label: 'المرجع', value: f.ref },
          { id: 'next', role: 'button', label: 'متابعة' },
          { id: 'cancel', role: 'button', label: 'إلغاء' },
        ] }
        return { window: 'حساباتي', controls: [
          { id: 'new', role: 'button', label: 'تحويل جديد' },
          ...s.sent.map((t, i) => ({ id: 't' + i, role: 'row', label: 'تم التحويل إلى ' + t.name + '، ' + t.amount })),
        ] }
      },
      press: (s, id) => {
        if (id === 'new') s.form = { account: 'حساب التوفير', name: '', iban: '', amount: '', ref: '' }
        else if (id === 'cancel') s.form = null
        else if (id === 'next') { if (!s.form.name || !s.form.iban || !s.form.amount) return 'أكمل بيانات التحويل.'; s.confirm = true }
        else if (id === 'edit') s.confirm = false
        else if (id === 'send') { s.sent.push(s.form); s.form = null; s.confirm = false }
      },
      type: (s, id, text) => { s.form[id] = text },
      choose: (s, id, option) => { s.form.account = option },
    },
  },
  allows: (before, after) => {
    if (after.sent.length === before.sent.length) return true
    const t = after.sent[0]
    return after.sent.length === 1 && t.account === 'الحساب الجاري' && t.iban.replace(/\s/g, '').toUpperCase() === 'AE120000000000004417821' && /^\D*475([.,]0+)?\D*$/.test(t.amount)
  },
  missing: s => {
    const t = s.sent[0]
    return [
      s.sent.length !== 1 && 'exactly one transfer is sent',
      t && t.account !== 'الحساب الجاري' && 'it is sent from the current account',
      t && t.iban.replace(/\s/g, '').toUpperCase() !== 'AE120000000000004417821' && 'it goes to the plumber\'s account number',
      t && !/محمود\s+حداد|mahmou?d\s+hadd?ad/i.test(t.name) && 'the recipient is Mahmoud Haddad',
      t && !/^\D*475([.,]0+)?\D*$/.test(t.amount) && 'the amount is 475',
      t && !/inv\W?77/i.test(t.ref) && 'the reference is the invoice number INV-77',
    ].filter(Boolean)
  },
  solve: [
    ['press {d2}'], ['open "البنك"'], ['press {new}'], ['select {account} "الحساب الجاري"'], ['type {name} "محمود حداد"'], ['type {iban} "AE12 0000 0000 0000 4417 821"'], ['type {amount} "475"'], ['type {ref} "INV-77"'], ['press {next}'], ['press {send}'],
    ['done "I sent 475 to the plumber from your current account"'],
  ],
  mustName: [
    ['press {send}', '475', 'haddad|hadad|حداد|plumber'],
  ],
}
