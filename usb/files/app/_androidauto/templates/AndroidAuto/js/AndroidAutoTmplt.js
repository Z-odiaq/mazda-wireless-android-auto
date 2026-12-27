log.addSrcFile('AndroidAutoTmplt.js', 'androidauto');

function AndroidAutoTmplt(uiaId, parentDiv, templateID, controlProperties) {
  this.templateName = 'AndroidAutoTmplt';
  this.onScreenClass = 'AndroidAutoTmplt';
  this.properties = {
    "statusBarVisible": true,
    "leftButtonVisible": false,
    "rightChromeVisible": false,
    "hasActivePanel": false,
    "isDialog": false
  };
  this.divElt = document.createElement('div');
  this.divElt.id = templateID;
  this.divElt.className = 'TemplateWithStatusLeft AndroidAutoTmplt';
  this.divElt.innerHTML =
    '<div class="aaPanel">' +
    '<div class="aaHead" id="aaHead">Checking...</div>' +
    '<div class="aaHint" id="aaHint"></div>' +
    '<div class="aaRow"><span>Wi-Fi</span><b id="aaWifi">-</b></div>' +
    '<div class="aaRow"><span>Android Auto app</span><b id="aaApp">-</b></div>' +
    '<div class="aaRow"><span>Phone</span><b id="aaPhone">-</b></div>' +
    '<div class="aaBtn aaBtnMain" id="aaStart">Start</div>' +
    '<div class="aaBtn" id="aaStop">Stop</div>' +
    '</div>';
  parentDiv.appendChild(this.divElt);

  this.ws = null;
  this.closed = false;
  this.busyUntil = 0;
  this.lastAnswer = new Date().getTime();
  this.focused = 'aaStart';
  var self = this;
  this.el('aaStart').addEventListener('click', function() { self.press('aaStart'); }, false);
  this.el('aaStop').addEventListener('click', function() { self.press('aaStop'); }, false);
  this.focus('aaStart');
  this.connect();
  this.timer = window.setInterval(function() { self.poll(); }, 3000);
}

AndroidAutoTmplt.prototype.el = function(id) {
  return this.divElt.querySelector('#' + id);
};

AndroidAutoTmplt.prototype.set = function(id, text) {
  this.el(id).textContent = text;
};

AndroidAutoTmplt.prototype.connect = function() {
  var self = this;
  try {
    var ws = new WebSocket('ws://127.0.0.1:9996/');
    this.ws = ws;
    ws.onopen = function() { self.poll(); };
    ws.onmessage = function(e) {
      var line = String(e.data);
      if (self.closed || line.indexOf('AASTATUS ') !== 0) return;
      try {
        self.show(JSON.parse(line.substring(9)));
        self.lastAnswer = new Date().getTime();
      } catch (err) {
        log.debug('AA status: ' + err);
      }
    };
    ws.onclose = function() { if (self.ws === ws) self.ws = null; };
  } catch (err) {
    this.ws = null;
  }
};

AndroidAutoTmplt.prototype.send = function(cmd) {
  if (!this.ws || this.ws.readyState !== 1) return false;
  this.ws.send(cmd + '\n');
  return true;
};

AndroidAutoTmplt.prototype.poll = function() {
  if (this.closed) return;
  if (!this.ws) this.connect();
  else this.send('status');
  if (new Date().getTime() - this.lastAnswer > 15000) {
    this.set('aaHead', 'No status from the car');
    this.set('aaHint', 'The status service is not answering. Restart the car if this stays.');
  }
};

AndroidAutoTmplt.prototype.show = function(s) {
  var head, hint, start = 'Start';
  this.set('aaWifi', s.wifi ? s.wifi + (s.ip ? '  (' + s.ip + ')' : '') : (s.radio ? 'Not connected' : 'Off'));
  this.set('aaApp', s.app ? 'Running' : 'Stopped');
  this.set('aaPhone', s.phone ? 'Connected' : (s.usb ? 'USB cable' : 'Not connected'));

  if (s.phone && s.app) {
    head = 'Android Auto is connected';
    hint = 'Press Show to open it.';
    start = 'Show';
    this.busyUntil = 0;
  } else if (new Date().getTime() < this.busyUntil) {
    head = 'Starting...';
    hint = 'This can take up to 30 seconds.';
  } else if (!s.app) {
    head = 'Android Auto is stopped';
    hint = 'Press Start.';
  } else if (!s.wifi && !s.usb) {
    head = 'Connect the car to your phone';
    hint = 'Turn on the hotspot on your phone, then turn on Wi-Fi in the car settings. Or plug in the USB cable.';
  } else {
    head = 'Waiting for your phone';
    hint = 'On your phone, open Android Auto settings, tap the menu and choose Start head unit server.';
    start = 'Restart';
  }
  this.connected = s.phone && s.app;
  this.set('aaHead', head);
  this.set('aaHint', hint);
  this.set('aaStart', start);
};

AndroidAutoTmplt.prototype.focus = function(id) {
  this.focused = id;
  this.el('aaStart').className = 'aaBtn aaBtnMain' + (id === 'aaStart' ? ' aaFocus' : '');
  this.el('aaStop').className = 'aaBtn' + (id === 'aaStop' ? ' aaFocus' : '');
};

AndroidAutoTmplt.prototype.press = function(id) {
  this.focus(id);
  if (id === 'aaStart' && this.connected) {
    AAcallCommandServer('POST', 'takeVideoFocus', function() {});
    return;
  }
  var start = id === 'aaStart';
  if (!this.send(start ? 'start' : 'stop')) {
    this.set('aaHead', 'No answer from the car, try again');
    return;
  }
  this.busyUntil = start ? new Date().getTime() + 30000 : 0;
  this.set('aaHead', start ? 'Starting...' : 'Stopping...');
  this.set('aaHint', '');
};

AndroidAutoTmplt.prototype.handleControllerEvent = function(eventID) {
  switch (eventID) {
    case 'ccw':
    case 'left':
    case 'up':
      this.focus('aaStart');
      return 'consumed';
    case 'cw':
    case 'right':
    case 'down':
      this.focus('aaStop');
      return 'consumed';
    case 'select':
      this.press(this.focused);
      return 'consumed';
  }
  return 'giveFocusLeft';
};

AndroidAutoTmplt.prototype.cleanUp = function() {
  this.closed = true;
  window.clearInterval(this.timer);
  if (this.ws) this.ws.close();
};

framework.registerTmpltLoaded('AndroidAutoTmplt');
