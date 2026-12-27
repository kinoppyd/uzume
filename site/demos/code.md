# 行を強調する

```ruby
def greeting(name)
  "Hello, #{name}!"
end
```
{: filename="greeting.rb" highlight="2"}

--- {scheme=dark}
# 1行に注目する

```erb
<header>
  <%= greeting(@user.name) %>
</header>
```
{: filename="app/views/users/show.html.erb" start="10" focus="11"}
