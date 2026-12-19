// Terii Print: the 3D view of the model window (« Modèle 3D »).
// Loads <model-viewer> (vendor/model-viewer.min.js) the first time a 3D
// model is shown, from this site only (no outside server, Draco decoder in
// vendor/draco/). Flutter creates the <model-viewer> element and calls:
//   tp3dSetup(el)                 once, when the element is created
//   tp3dColour(el, '#rrggbb', silk)  when the customer picks a colour
(function () {
  var started = false;

  window.tp3dLoad = function () {
    if (started) return;
    started = true;
    self.ModelViewerElement = self.ModelViewerElement || {};
    self.ModelViewerElement.dracoDecoderLocation = new URL('vendor/draco/', document.baseURI).href;
    var s = document.createElement('script');
    s.type = 'module';
    s.src = new URL('vendor/model-viewer.min.js', document.baseURI).href;
    document.head.appendChild(s);
  };

  // Seen from higher up for flat models (keychains, bookmarks), from the
  // side for tall ones: the same views as the « Aperçu 3D » pictures.
  function frame(el) {
    try {
      var d = el.getDimensions();
      var big = Math.max(d.x, d.z);
      var phi = d.y < 0.3 * big ? 40 : d.y < 0.9 * big ? 54 : 68;
      el.cameraOrbit = '28deg ' + phi + 'deg auto';
      el.jumpCameraToGoal();
    } catch (e) {}
  }

  // Single-colour models only (one material): the colour the customer chose.
  function paint(el) {
    var c = el.getAttribute('data-colour');
    if (!c || !el.model) return;
    var mats = el.model.materials;
    if (!mats || mats.length !== 1) return;
    var silk = el.getAttribute('data-silk') === '1';
    var pbr = mats[0].pbrMetallicRoughness;
    try {
      pbr.setBaseColorFactor(c);
      pbr.setMetallicFactor(silk ? 0.25 : 0);
      pbr.setRoughnessFactor(silk ? 0.32 : 0.55);
    } catch (e) {}
  }

  window.tp3dSetup = function (el) {
    window.tp3dLoad();
    el.addEventListener('load', function () {
      frame(el);
      paint(el);
    });
  };

  window.tp3dColour = function (el, hex, silk) {
    el.setAttribute('data-colour', hex);
    el.setAttribute('data-silk', silk ? '1' : '0');
    paint(el);
  };
})();
