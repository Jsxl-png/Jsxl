/* Original compact GIF decoder for this browser-only preview.
 * Supports GIF87a/89a, local/global palettes, LZW, interlace, transparency,
 * disposal 0/1/2/3 and frame delays. No network or third-party dependency.
 */
window.decodeLocalGIF = function (buffer) {
  const b = new Uint8Array(buffer); let p = 0;
  const fail = message => { throw new Error(message); };
  const byte = () => p < b.length ? b[p++] : fail('GIF 数据不完整');
  const word = () => byte() | byte() << 8;
  const header = String.fromCharCode(...b.slice(0, 6)); p = 6;
  if (!/^GIF8[79]a$/.test(header)) fail('请选择有效的 GIF 文件');
  const width = word(), height = word();
  if (!width || !height || width > 1024 || height > 1024) fail('GIF 尺寸上限为 1024 × 1024');
  const packed = byte(); byte(); byte();
  const palette = count => { const out = b.slice(p, p + count * 3); p += count * 3; if (p > b.length) fail('调色板不完整'); return out; };
  const globalPalette = packed & 128 ? palette(1 << ((packed & 7) + 1)) : null;
  function blocks() {
    const parts = []; let size, total = 0;
    while ((size = byte())) { if (p + size > b.length) fail('GIF 数据块不完整'); parts.push(b.slice(p, p + size)); p += size; total += size; }
    const out = new Uint8Array(total); let at = 0;
    for (const part of parts) { out.set(part, at); at += part.length; }
    return out;
  }
  function lzw(min, data, count) {
    if (min < 2 || min > 8) fail('GIF LZW 码长无效');
    const clear = 1 << min, end = clear + 1;
    const prefix = new Uint16Array(4096), suffix = new Uint8Array(4096), stack = new Uint8Array(4097), out = new Uint8Array(count);
    let bits = min + 1, next = end + 1, old = -1, first = 0, bit = 0, at = 0, safety = 0;
    function readCode() { if (bit + bits > data.length * 8) return -1; let code = 0; for (let k = 0; k < bits; k++) code |= (data[(bit + k) >> 3] >> ((bit + k) & 7) & 1) << k; bit += bits; return code; }
    while (at < count) {
      let code = readCode(); if (code < 0 || code === end) break;
      if (code === clear) { bits = min + 1; next = end + 1; old = -1; continue; }
      const input = code; let sp = 0;
      if (code >= next) { if (code !== next || old < 0) fail('GIF 压缩数据无效'); stack[sp++] = first; code = old; }
      while (code >= clear) { if (code >= next || sp >= 4096 || ++safety > count * 20 + 10000) fail('GIF 字典数据无效'); stack[sp++] = suffix[code]; code = prefix[code]; }
      first = code; stack[sp++] = first;
      while (sp && at < count) out[at++] = stack[--sp];
      if (old >= 0 && next < 4096) { prefix[next] = old; suffix[next] = first; next++; if (next === 1 << bits && bits < 12) bits++; }
      old = input;
    }
    if (at !== count) fail('GIF 像素数据不完整');
    return out;
  }
  const screen = document.createElement('canvas'); screen.width = width; screen.height = height;
  const ctx = screen.getContext('2d'); const frames = [];
  let gce = { disposal: 0, delay: 100, transparent: -1 }, previous = null, total = 0;
  while (p < b.length) {
    const marker = byte();
    if (marker === 0x3b) break;
    if (marker === 0x21) {
      const type = byte();
      if (type === 0xf9) {
        if (byte() !== 4) fail('GIF 控制扩展无效');
        const flags = byte(), delay = word() * 10, transparent = byte();
        if (byte() !== 0) fail('GIF 控制扩展未结束');
        gce = { disposal: flags >> 2 & 7, delay: Math.max(20, delay || 100), transparent: flags & 1 ? transparent : -1 };
      } else blocks();
      continue;
    }
    if (marker !== 0x2c) fail('GIF 帧标记无效');
    if (frames.length >= 180 || (frames.length + 1) * width * height > 30000000) fail('GIF 帧数或总像素超出预览上限');
    const x = word(), y = word(), w = word(), h = word(), flags = byte();
    if (!w || !h || x + w > width || y + h > height) fail('GIF 帧区域无效');
    const colors = flags & 128 ? palette(1 << ((flags & 7) + 1)) : globalPalette;
    if (!colors) fail('GIF 缺少调色板');
    const min = byte(), indices = lzw(min, blocks(), w * h);
    if (previous) {
      if (previous.disposal === 2) ctx.clearRect(previous.x, previous.y, previous.w, previous.h);
      else if (previous.disposal === 3 && previous.saved) ctx.putImageData(previous.saved, 0, 0);
    }
    const saved = gce.disposal === 3 ? ctx.getImageData(0, 0, width, height) : null;
    const tile = document.createElement('canvas'); tile.width = w; tile.height = h;
    const tc = tile.getContext('2d'), image = tc.createImageData(w, h); let rowAt = 0;
    const rows = [];
    if (flags & 64) { for (const [start, step] of [[0,8],[4,8],[2,4],[1,2]]) for (let row = start; row < h; row += step) rows.push(row); }
    else for (let row = 0; row < h; row++) rows.push(row);
    for (const row of rows) for (let col = 0; col < w; col++) {
      const index = indices[rowAt++], target = (row * w + col) * 4;
      if (index === gce.transparent) continue;
      if (index * 3 + 2 >= colors.length) fail('GIF 调色板索引无效');
      image.data[target] = colors[index * 3]; image.data[target + 1] = colors[index * 3 + 1]; image.data[target + 2] = colors[index * 3 + 2]; image.data[target + 3] = 255;
    }
    tc.putImageData(image, 0, 0); ctx.drawImage(tile, x, y);
    const frame = document.createElement('canvas'); frame.width = width; frame.height = height; frame.getContext('2d').drawImage(screen, 0, 0);
    frames.push({ image: frame, delay: gce.delay, start: total }); total += gce.delay;
    previous = { x, y, w, h, disposal: gce.disposal, saved }; gce = { disposal: 0, delay: 100, transparent: -1 };
  }
  if (!frames.length) fail('GIF 中没有可显示的帧');
  return { frames, total, width, height };
};
