---
globals:
  - component: irb
    trigger: i
    lifecycle: suspend
---
# 1行ずつ挿入

```ruby
a = [1, 2, 3]
a.map { |n| n * 2 }
```
{: irb-lines="i"}

---
# まとめて挿入

```ruby
def twice(n)
  n * 2
end
```
{: irb="i"}
