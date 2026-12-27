/* Läuft vor dem ersten Bild: gewähltes Design sofort setzen, damit helle Designs nicht erst dunkel aufblitzen */
'use strict';
try { if (!/(^#|&)demo/.test(location.hash)) document.documentElement.dataset.design = JSON.parse(localStorage.getItem('df:p.design')) || 'GLAS'; } catch { }
