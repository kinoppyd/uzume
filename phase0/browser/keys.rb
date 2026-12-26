doc = JS.document
label = doc.getElementById('step')
step = 1
doc.addEventListener('keydown') do |event|
  case event[:key].to_s
  when 'ArrowRight'
    step += 1
  when 'ArrowLeft'
    step -= 1 if step > 1
  end
  label[:textContent] = "Step #{step}"
end
label[:textContent] = "Step #{step}"
