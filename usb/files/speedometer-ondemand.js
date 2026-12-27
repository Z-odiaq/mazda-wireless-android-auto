// SpeedoSocket: added by the Android Auto installer. Stands in for WebSocket below, so
// that the speedometer reads data only while its app is open.
var speedoSocketList = [];
function speedoIsOpen() { return framework.getCurrentApp() === '_speedometer'; }
function SpeedoSocket(url) {
  this.url = url;
  this.ws = null;
  this.wait = 0;
  speedoSocketList.push(this);
}
SpeedoSocket.prototype.send = function(text) { if (this.ws) { this.ws.send(text); } };
SpeedoSocket.prototype.close = function() {
  var ws = this.ws;
  this.ws = null;
  if (ws) { ws.close(); }
};
SpeedoSocket.prototype.connect = function() {
  var self = this;
  var ws = this.ws = new WebSocket(this.url);
  ws.onopen = function(e) { if (self.ws === ws && self.onopen) { self.onopen(e); } };
  ws.onmessage = function(e) { if (self.ws === ws && self.onmessage) { self.onmessage(e); } };
  ws.onclose = function() {
    // Lost while the app is open: try again in 3 seconds.
    if (self.ws === ws) { self.ws = null; self.wait = 3; }
  };
};
setInterval(function() {
  var open = speedoIsOpen();
  speedoSocketList.forEach(function(s) {
    if (!open) { s.wait = 0; s.close(); }
    else if (!s.ws && s.wait-- <= 0) { s.connect(); }
  });
}, 1000);
// End of SpeedoSocket
