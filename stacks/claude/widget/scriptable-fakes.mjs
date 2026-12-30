import vm from 'node:vm';

// Stand-ins for the Scriptable globals the widget draws with. They record what was drawn.
// Every object is sealed and has only documented members, so a misspelled property or an
// invented method throws here instead of being ignored on the phone.

class Color {
  constructor(hex, alpha = 1) {
    this.hex = hex;
    this.alpha = alpha;
    Object.seal(this);
  }
  static white() {
    return new Color('#FFFFFF');
  }
  static dynamic(light, dark) {
    return { light, dark };
  }
}

class Size {
  constructor(width, height) {
    Object.assign(this, { width, height });
  }
}

class Point {
  constructor(x, y) {
    Object.assign(this, { x, y });
  }
}

class Rect {
  constructor(x, y, width, height) {
    Object.assign(this, { x, y, width, height });
  }
}

const font = (style) => (size) => ({ style, size });
const Font = {
  systemFont: font('regular'),
  mediumSystemFont: font('medium'),
  semiboldSystemFont: font('semibold'),
  boldSystemFont: font('bold'),
  boldMonospacedSystemFont: font('boldMonospaced'),
};

class Path {
  outlines = [];
  addLines(points) {
    this.outlines.push({ lines: points });
  }
  addRoundedRect(rect, cornerWidth, cornerHeight) {
    this.outlines.push({ rect, cornerWidth, cornerHeight });
  }
}

class DrawContext {
  size = null;
  opaque = true;
  respectScreenScale = false;
  #ops = [];
  #path = [];
  #fill = null;
  #stroke = null;
  #lineWidth = 1;
  #font = null;
  #textColor = null;
  #textAlign = 'left';
  constructor() {
    Object.seal(this);
  }
  addPath(path) {
    // Scriptable fills and strokes only the path added last.
    this.#path = path.outlines;
  }
  setFillColor(color) {
    this.#fill = color;
  }
  setStrokeColor(color) {
    this.#stroke = color;
  }
  setLineWidth(width) {
    this.#lineWidth = width;
  }
  setFont(value) {
    this.#font = value;
  }
  setTextColor(color) {
    this.#textColor = color;
  }
  setTextAlignedCenter() {
    this.#textAlign = 'center';
  }
  drawTextInRect(text, rect) {
    const style = { font: this.#font, color: this.#textColor, align: this.#textAlign };
    this.#ops.push({ op: 'text', text, rect, ...style });
  }
  fillPath() {
    this.#ops.push({ op: 'fill', color: this.#fill, outlines: this.#path });
    this.#path = [];
  }
  strokePath() {
    this.#ops.push({ op: 'stroke', color: this.#stroke, lineWidth: this.#lineWidth, outlines: this.#path });
    this.#path = [];
  }
  getImage() {
    return { size: this.size, ops: this.#ops };
  }
}

class WidgetText {
  type = 'text';
  font = null;
  textColor = null;
  lineLimit = 0;
  minimumScaleFactor = 1;
  constructor(text) {
    if (text !== String(text)) throw new TypeError('addText expects a string');
    this.text = text;
    Object.seal(this);
  }
}

class WidgetImage {
  type = 'image';
  imageSize = null;
  constructor(image) {
    this.image = image;
    Object.seal(this);
  }
}

class Container {
  children = [];
  #add(child) {
    this.children.push(child);
    return child;
  }
  addText(text) {
    return this.#add(new WidgetText(text));
  }
  addImage(image) {
    return this.#add(new WidgetImage(image));
  }
  addSpacer(length = null) {
    return this.#add({ type: 'spacer', length });
  }
  addStack() {
    return this.#add(new WidgetStack());
  }
}

class WidgetStack extends Container {
  type = 'stack';
  size = null;
  backgroundImage = null;
  layout = 'horizontal';
  align = null;
  constructor() {
    super();
    Object.seal(this);
  }
  layoutHorizontally() {
    this.layout = 'horizontal';
  }
  layoutVertically() {
    this.layout = 'vertical';
  }
  centerAlignContent() {
    this.align = 'center';
  }
}

class ListWidget extends Container {
  type = 'widget';
  refreshAfterDate = null;
  backgroundColor = null;
  addAccessoryWidgetBackground = false;
  padding = null;
  constructor() {
    super();
    Object.seal(this);
  }
  setPadding(top, leading, bottom, trailing) {
    this.padding = [top, leading, bottom, trailing];
  }
}

const CACHE_PATH = '/documents/claude-widget-cache.json';

/**
 * Run the whole widget script once, as iOS would, and return the widget it set.
 *
 * `responses` maps a route (`/api/usage`, `/api/trends`) to its JSON; a route left out fails
 * the way an unreachable Mac does. `cache` is Claude's saved reading, or null for none.
 * `parameter` is the widget's Parameter field. Pass `files` (path to text) to seed or read the
 * documents folder, and `requests` to collect the URLs asked for.
 */
export async function drawWidget(
  source,
  { family, now, responses = {}, cache = null, parameter = null, files = new Map(), requests = [] },
) {
  if (cache) files.set(CACHE_PATH, JSON.stringify(cache));
  const shown = [];
  let completed = 0;

  class FixedDate extends Date {
    constructor(...parts) {
      super(...(parts.length > 0 ? parts : [now.getTime()]));
    }
  }

  class Request {
    timeoutInterval = 60;
    response = null;
    constructor(url) {
      this.url = url;
      Object.seal(this);
    }
    async loadJSON() {
      requests.push(this.url);
      const body = responses[new URL(this.url).pathname];
      if (!body) throw new Error('The request timed out.');
      this.response = { statusCode: 200 };
      return structuredClone(body);
    }
  }

  const context = vm.createContext({
    Color,
    Date: FixedDate,
    DrawContext,
    FileManager: {
      local: () => ({
        documentsDirectory: () => '/documents',
        joinPath: (a, b) => `${a}/${b}`,
        fileExists: (path) => files.has(path),
        readString: (path) => files.get(path),
        writeString: (path, text) => files.set(path, text),
      }),
    },
    Font,
    ListWidget,
    Path,
    Point,
    Rect,
    Request,
    Script: {
      setWidget: (widget) => shown.push(widget),
      complete: () => {
        completed += 1;
      },
    },
    Size,
    args: { widgetParameter: parameter },
    config: { widgetFamily: family, runsInWidget: true },
  });
  // Strict mode is what makes a write to an unknown property of a sealed object throw.
  await vm.runInContext(`(async () => {\n'use strict';\n${source}\n})()`, context);
  if (shown.length !== 1 || completed !== 1) {
    throw new Error(`expected one widget and one Script.complete(), got ${shown.length} and ${completed}`);
  }
  return shown[0];
}

/** Every text in the widget, in drawing order. */
export function texts(node) {
  if (node.type === 'text') return [node.text];
  return (node.children ?? []).flatMap(texts);
}
