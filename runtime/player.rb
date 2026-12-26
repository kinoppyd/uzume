# Main VM owns keyboard policy and movement. A frame is a complete state.
doc = JS.document
host = JS.global
last = host[:frameCount].to_i - 1
move = ->(delta) do
  index = host[:frameIndex].to_i + delta
  index = 0 if index < 0
  index = last if index > last
  host.showFrame(index)
end

doc.addEventListener('keydown', sync: true) do |e|
  next if host[:uzume].handleKey(e).to_s == 'true'
  next if e[:ctrlKey].to_s == 'true' || e[:metaKey].to_s == 'true' || e[:altKey].to_s == 'true'
  case e[:key].to_s
  when 'ArrowRight', 'ArrowDown', 'PageDown', ' '
    e.preventDefault
    move.call(1)
  when 'ArrowLeft', 'ArrowUp', 'PageUp'
    e.preventDefault
    move.call(-1)
  when '.'
    host.toggleMotion()
  when 'Home'
    host.showFrame(0)
  when 'End'
    host.showFrame(last)
  end
end
doc.getElementById('prev').addEventListener('click') { move.call(-1) }
doc.getElementById('next').addEventListener('click') { move.call(1) }
doc.getElementById('stage').setAttribute('data-ready', 'true')
