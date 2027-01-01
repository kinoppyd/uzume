# frozen_string_literal: true

require "zlib"

module Uzume
  # QR Model 2, byte mode, error correction M. The live backend supplies an
  # ASCII HTTP(S) URL. No segment optimizer or image library is required.
  class QR
    # ISO/IEC 18004 block parameters, indexed by version minus one.
    BLOCKS = [1,1,1,2,2,4,4,4,5,5,5,8,9,9,10,10,11,13,14,16,17,17,18,20,21,23,25,26,28,29,31,33,35,37,38,40,43,45,47,49].freeze
    ECC = [10,16,26,18,24,16,18,22,22,26,30,22,22,24,24,28,28,26,26,26,26,28,28,28,28,28,28,28,28,28,28,28,28,28,28,28,28,28,28,28].freeze
    WORDS = [26,44,70,100,134,172,196,242,292,346,404,466,532,581,655,733,815,901,991,1085,1156,1258,1364,1474,1588,1706,1828,1921,2051,2185,2323,2465,2611,2761,2876,3034,3196,3362,3532,3706].freeze

    def initialize(url)
      index = WORDS.each_index.find do |i|
        url.bytesize + (i < 9 ? 2 : 3) <= WORDS[i] - BLOCKS[i] * ECC[i]
      end
      raise ArgumentError, "参加URLが長すぎます" unless index
      @version = index + 1
      @size = 17 + 4 * @version
      @cells = Array.new(@size) { Array.new(@size) }
      patterns
      write_data(encode(url, index))
    end

    def terminal
      rows = padded
      rows << Array.new(rows.first.size, 0)
      rows.each_slice(2).map do |top, bottom|
        line = top.each_index.map { |x| [" ", "▀", "▄", "█"][top[x] + 2 * bottom[x]] }.join
        "\e[30;47m#{line}\e[0m\n"
      end.join
    end

    # Grayscale PNG. Prefix each scanline with filter 0.
    def png
      width = (@size + 8) * 4
      pixels = +"".b
      padded.each do |row|
        line = row.flat_map { |bit| [255 - bit * 255] * 4 }.pack("C*")
        pixels << ("\x00".b + line) * 4
      end
      header = [width, width, 8, 0, 0, 0, 0].pack("NNCCCCC")
      "\x89PNG\r\n\x1a\n".b + chunk("IHDR", header) + chunk("IDAT", Zlib.deflate(pixels)) + chunk("IEND", "".b)
    end

    private

    def padded
      border = Array.new(4) { Array.new(@size + 8, 0) }
      border + @cells.map { |row| [0] * 4 + row + [0] * 4 } + border
    end

    def chunk(name, bytes)
      data = name.b + bytes
      [bytes.bytesize].pack("N") + data + [Zlib.crc32(data)].pack("N")
    end

    def multiply(a, b)
      product = 0
      while b > 0
        product ^= a if b.odd?
        a <<= 1
        a ^= 0x11d if a > 255
        b >>= 1
      end
      product
    end

    def encode(url, index)
      blocks = BLOCKS[index]
      degree = ECC[index]
      count = WORDS[index] - blocks * degree
      # Byte mode (0100), length, data and a four-bit terminator.
      length = url.bytesize
      data = index < 9 ? [64 | (length >> 4)] : [64 | (length >> 12), (length >> 4) & 255]
      carry = (length & 15) << 4
      url.each_byte do |byte|
        data << (carry | (byte >> 4))
        carry = (byte & 15) << 4
      end
      data << carry
      (count - data.size).times { |i| data << (i.even? ? 236 : 17) }

      # Reed-Solomon generator over GF(256). Short blocks precede long ones.
      generator = [1]
      power = 1
      degree.times do
        generator = (generator + [0]).zip([0] + generator).map { |a,b| a ^ multiply(b, power) }
        power = multiply(power, 2)
      end
      parts = []
      checks = []
      blocks.times do |i|
        part = data.shift(count / blocks + (i >= blocks - count % blocks ? 1 : 0))
        parts << part
        work = part + [0] * degree
        part.size.times do |j|
          factor = work[j]
          generator.each_with_index { |coef, k| work[j+k] ^= multiply(factor, coef) }
        end
        checks << work.last(degree)
      end
      [parts, checks].flat_map do |group|
        (0...group.last.size).flat_map { |i| group.map { |part| part[i] }.compact }
      end
    end

    def patterns
      n = @size
      n.times { |i| @cells[6][i] = @cells[i][6] = 1 - i % 2 }
      [[3,3], [n-4,3], [3,n-4]].each do |cx,cy|
        (-4..4).each do |y|
          (-4..4).each do |x|
            next unless (cx+x).between?(0,n-1) && (cy+y).between?(0,n-1)
            @cells[cy+y][cx+x] = [2,4].include?([x.abs,y.abs].max) ? 0 : 1
          end
        end
      end
      if @version >= 2
        gaps = @version / 7 + 1
        spacing = @version == 32 ? 26 : ((n - 13 + 2*gaps - 1) / (2*gaps)) * 2
        centers = [6] + Array.new(gaps) { |i| n - 7 - i * spacing }
        centers.each do |cy|
          centers.each do |cx|
            next if (cy == 6 && [6,n-7].include?(cx)) || (cx == 6 && cy == n-7)
            (-2..2).each do |y|
              (-2..2).each { |x| @cells[cy+y][cx+x] = [x.abs,y.abs].max == 1 ? 0 : 1 }
            end
          end
        end
      end
      if @version >= 7
        bits = bch(@version, 12, 0x1f25)
        18.times do |i|
          a = n - 11 + i % 3
          b = i / 3
          @cells[a][b] = @cells[b][a] = (bits >> i) & 1
        end
      end
      format_bits(0)
    end

    def bch(value, width, polynomial)
      rest = value
      width.times do
        rest <<= 1
        rest ^= polynomial if rest >= (1 << width)
      end
      (value << width) | rest
    end

    def format_bits(mask)
      bits = bch(mask, 10, 0x537) ^ 0x5412
      15.times do |i|
        bit = (bits >> i) & 1
        if i < 8
          @cells[i < 6 ? i : i+1][8] = bit
          @cells[8][@size-1-i] = bit
        else
          @cells[8][i == 8 ? 7 : 14-i] = bit
          @cells[@size-15+i][8] = bit
        end
      end
      @cells[@size-8][8] = 1
    end

    def write_data(words)
      right = @size - 1
      up = true
      index = 0
      while right > 0
        right -= 1 if right == 6
        @size.times do |row|
          y = up ? @size - 1 - row : row
          [right, right-1].each do |x|
            next if @cells[y][x]
            bit = ((words[index / 8] || 0) >> (7 - index % 8)) & 1
            # Mask 0 alternates both axes, including remainder bits.
            @cells[y][x] = bit ^ (1 - (x+y) % 2)
            index += 1
          end
        end
        right -= 2
        up = !up
      end
    end
  end
end
