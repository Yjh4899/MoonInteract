const byId = id => document.getElementById(id)
const buttons = document.querySelectorAll('[data-key]')
const labels = {
  setup: ['等待名称提示', '输入项目名', '选择模板', '核对生成消息', '检查退出码'],
  sqlite: ['创建数据表', '写入一行', '查询记录', '核对独立结果行', '退出 SQLite', '检查退出码'],
  retry: ['发送非法选项', '匹配错误消息', '重试有效选项', '确认已接受', '检查退出码'],
  timeout: ['等待就绪提示', '等待目标提示']
}
let active, position, timer, frames, command
const play = byId('play')

function splitOutput({output, report, scenario}) {
  // Map the original wait events to the separately recorded PTY text.
  const frames = []
  let offset = 0
  for (const event of report.trace) {
    const step = scenario.steps[event.step - 1]
    const choice = step.choices?.[event.selected_choice - 1] ?? step
    const literal = choice.text ?? step.text
    let end = offset
    if (event.status === 'failed' || event.operation === 'exit') {
      end = output.length
    } else if (event.operation === 'send') {
      end += step.text.length + 1
    } else if (choice.regex) {
      // The two recorded regex assertions end at the next complete line.
      end = output.indexOf('\n', offset) + 1
    } else {
      const at = output.indexOf(literal, offset)
      if (at < 0) throw Error('Missing prompt in recording')
      end = at + literal.length
    }
    if (choice.reply) end = output.indexOf('\n', end) + 1
    if (end < offset || end > output.length) throw Error('Invalid transcript boundary')
    frames.push(output.slice(0, end))
    offset = end
  }
  return frames
}

function render() {
  const {report, scenario} = recordings[active]
  const done = position === frames.length
  byId('output').textContent = frames[position - 1] ?? ''
  byId('counter').textContent = position + ' / ' + frames.length
  byId('next').disabled = done && !!timer
  byId('next').textContent = done ? '从头单步' : '下一步'
  byId('events').replaceChildren(...report.trace.map((event, i) => {
    const li = document.createElement('li')
    const mark = document.createElement('span')
    li.className = i < position ? event.status : 'pending'
    mark.textContent = i >= position ? '○' : event.status === 'passed' ? '✓' : '×'
    const step = scenario.steps[i]
    const choice = step.choices?.[event.selected_choice - 1] ?? step
    const detail = step.choices ? '候选 ' + event.selected_choice + ' · ' + choice.reply :
      event.operation === 'send' ? step.text : event.operation === 'exit' ? String(step.code) :
      choice.reply && active !== 'sqlite' ? choice.reply : step.text || ''
    li.append(mark, labels[active][i] + (detail ? '  ' + detail : ''))
    return li
  }))
  const result = byId('result')
  result.className = done && !report.ok ? 'failure' : ''
  result.textContent = !done ? '回放中 · 第 ' + position + ' 步' : report.ok ?
    report.steps + ' 步全部通过 · 退出码 0' :
    '预期超时 · 第 ' + report.step + ' 步等待 ' + scenario.step_timeout_ms + ' ms · 退出码 1'
  play.textContent = timer ? 'Ⅱ 暂停' : done ? '▶ 重播' : '▶ 继续'
}

function pause() {
  clearInterval(timer)
  timer = null
}

function select(key) {
  pause()
  active = key
  frames = splitOutput(recordings[key])
  position = frames.length
  const path = 'examples/' + key + '.json'
  command = './mooninteract run ' + path + ' --trace'
  byId('command').textContent = command
  byId('file').textContent = path
  byId('source').href = 'https://github.com/Yjh4899/MoonInteract/blob/v0.1.17/' + path
  byId('report').textContent = JSON.stringify(recordings[key].report, null, 2)
  byId('copy').textContent = '复制复现命令'
  for (const button of buttons) button.setAttribute('aria-pressed', button.dataset.key === key)
  render()
}

for (const button of buttons) button.onclick = () => select(button.dataset.key)
play.onclick = () => {
  if (timer) pause()
  else {
    if (position === frames.length) position = 0
    timer = setInterval(() => {
      position++
      if (position === frames.length) pause()
      render()
    }, 1050)
  }
  render()
}
byId('next').onclick = () => {
  pause()
  position = position === frames.length ? 1 : position + 1
  render()
}
byId('copy').onclick = async () => {
  try {
    await navigator.clipboard.writeText(command)
    byId('copy').textContent = '已复制'
  } catch {
    const range = document.createRange()
    range.selectNodeContents(byId('command'))
    window.getSelection().removeAllRanges()
    window.getSelection().addRange(range)
    byId('copy').textContent = '已选中，请复制'
  }
}
select('setup')
