def call(receiver, name, *args)
  receiver.__send__(name, *args)
end
m = call(1, :method, :quo)
p m.arity
p m.call(2)
