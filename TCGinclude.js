function options() {
  return { americanstyle: 1 };
}

function recap(pair_id) {
  var p = pairdata();
  var data = boarddata();
  var top = data[0], handix = data[1];
  var hasContracts = data[3], hasLeads = data[4], b = data[5];
  var tmp, oneSection;
  var contr, pardname, oppsnames, ETF, Olead; 
  var section, dir, isHowell, title_pair_id, title, pair_id_nodir, pairnames;
  var i, winwidth, w, d, ix, parenturl, parentjs, js, css;
  var bnum, round, pscore, nscore, pct, cname, cname1, cname2;
  var psum = 0, nboards = 0, npos = 0, nneg = 0;
	var HCP = HCPdata();
  var p1HCP=0, p2HCP=0; // RWG HCP calc
	var NHCP=0, SHCP=0, EHCP=0, WHCP=0 ; // RWG HCP calc
	var aveNHCP=0, aveSHCP=0, aveEHCP=0, aveWHCP=0, ave1HCP, ave2HCP; 
  var declr ='';
  var p1numplayed = 0, p1declrmps = 0, p2numplayed = 0, p2declrmps = 0;
  var nplayed = 0, ndeclrmps = 0, splayed = 0, sdeclrmps = 0;
  var eplayed = 0, edeclrmps = 0, wplayed = 0, wdeclrmps = 0;
  var numdefended = 0, defendrmps = 0, numPOs = 0, POmps = 0; 
  var p1scr = 0, p2scr = 0, defscr = 0, POscr; // RWG score calc
  var nscr = 0, sscr = 0, escr = 0, wscr = 0; // RWG score calc
  var ndataPerResult = 4 + hasContracts + hasLeads; 
  var topMpScores = [], topNSMpScore = [], topEWMpScore = [] ;
  var NSMpScores = [], NSpairs = [], EWMpScores = [], EWpairs = [];
  var j, handresults, currentdir = '?'; 
  var numtops = 0, numcoldtops = 0;
  var suit, suitHTML, leadFlag, leadClass, rs, evtpct;
  // var astyle = options().americanstyle;
  var tricks, americanstyle = options().americanstyle;
  
  tmp = b[0][2].charCodeAt(0);
  oneSection = (tmp >= 48 && tmp < 59);

  tmp = pair_id.charCodeAt(1);
  section = pair_id.substr(0, (tmp >= 48 && tmp < 59) ? 1 : 2);

	// TCG convention: single section pairs have suffix "NS"  e.g. A1NS..A10NS
	// two section (NS & EW) pairs are named:  e.g. A1N..A9N and A1E..A9E
  tmp = pair_id.charAt(pair_id.length-1); // search next-to-last char
  isHowell = (tmp !== 'N' && tmp !== 'E'); // isHowell true when next-to-last is a number
  if (!isHowell) { dir = tmp; } else { dir = ''; }

  title_pair_id = pair_id.substring(section.length, pair_id.length - (isHowell ? 2 : 0));
    
  title = 'Recap for ' + 'pair ' + title_pair_id;
  if (!isHowell) { title += (dir === 'N' ? ' North-South' : ' East-West'); }
  if (!oneSection) { title += ' (Section ' + section + ')'; }

  pairnames = pairnameLookup(p, pair_id);

  winwidth = 630;
  
  if (hasContracts) { winwidth += 80; }
  if (hasLeads) { winwidth += 30; }
  w = window.open('', '', 'width=' + winwidth + ',height=860,scrollbars=yes');
  if (w.focus) { w.focus(); }
  d = w.document;
  
  parenturl = window.location.origin + window.location.pathname;
    
  js = '<' + 'script type="text/javascript">\n' +    'function gotobnum(url, bnum) {\n' +
    '  var urlbnum = url + "#board_results" + bnum;\n' +
    '  window.open(urlbnum, url);\n' +
    '}\n' +
    '<\/script>\n';
  
  css = '<style type="text/css">\n' +
    'body, h1 {\n' +
    '  font-size: 11pt;\n' +
    '  margin-top:    0.6em;\n' +
    '  margin-bottom: 0.4em;\n' +
    '}\n' +
    '.center { text-align: center; }\n' +
    '.right { text-align: right; }\n' +
    '.ds, .hs { color: red; }\n' +
    '.results { border-spacing: 1em 0em; }\n' +
    '.results thead { font-weight: bold; }\n' +
    '.bnum { color: blue; }\n' +
    '.bnum:hover { background-color: yellow; text-decoration: underline; }\n' +
    '.top    { background-color: #80FF80; }\n' +
    '.top30  { background-color: #C0FFC0; }\n' +
    '.middle { background-color: white; }\n' +
    '.bottom { background-color: #FF8080; }\n' +
    '.bot30  { background-color: #FFC0C0; }\n' +
    '.opplead { background-color: #FFFFAA; border: solid #606060 1px; padding-left: 1px; padding-right: 1px; }\n' +
    '.badlead { background-color: #FFC0C0; border: solid #606060 1px; padding-left: 1px; padding-right: 1px; }\n'  +
    '<\/style>\n';

  d.write('<!DOCTYPE html>\n');
  d.write('<html lang="en">\n<head>\n');
  d.write('<meta http-equiv="Content-Type" content="text/html; charset=iso-8859-1">\n');
  d.write('<meta http-equiv="Content-Style-Type" content="text/css">\n');
  d.write('<meta http-equiv="Content-Script-Type" content="text/javascript">\n');  
  d.write('<title>' + title +'<\/title>\n\n' + js + '\n' + css + '<\/head>\n<body>\n\n');

  d.write('<h1 class="center">' + title + '<br>' + (pairnames[0] + ' &amp; ' + pairnames[1]) + '<\/h1>\n\n');
  
  /* Generate results for each board */
  d.write('<table class="results">\n');
  d.write('<thead><tr><td>Bd<\/td><td class="right">Plus<\/td><td class="right">Minus<\/td><td class="right">Pts<\/td><td class="right">Pct<\/td>');
  if (hasContracts) { d.write('<td>Contract<\/td>'); }
  if (hasLeads) { d.write('<td>Ld<\/td>'); }
  d.write('<td>Opponents<\/td><\/tr><\/thead>\n');
  d.write('<tbody>\n');

  pair_id_nodir = pair_id;
  if (!isHowell)  { pair_id_nodir = pair_id_nodir.substr(0,pair_id_nodir.length-1); }
  if (oneSection) { pair_id_nodir = pair_id_nodir.substr(1,pair_id_nodir.length-1); }
  
  for (i=0; i < handix.length; i++) {
    bnum = handix[i];
		handresults = Object.values(b[i]); // convert object b[i] into an array

    rs = scoreLookup(b[i], top, pair_id_nodir, dir, hasContracts, hasLeads);
    if (rs[0] === -1) { continue; }

    for (j=0; j < handresults.length; j+= ndataPerResult) {
      NSMpScores.push(handresults[j+1]); // list of NS mtchpts
      NSpairs.push(handresults[j+2]);    // list of NS pair numbers
      EWMpScores.push(top - handresults[j+1]); // list of EW mtchpts
      EWpairs.push(handresults[j+3]);    // list of EW pair numbers
    }

		// determine direction for this hand (= currentdir)
    if (NSpairs.indexOf(pair_id) != -1) { // this pair sat NS for this board
      currentdir = "N";
    }
    else if (EWpairs.indexOf(pair_id) != -1) { // this pair sat EW for this board 
      currentdir = "E";
    }
    else { currentdir ="?";} // should never happen

		// find top each dir
		topNSMpScore = Math.max.apply(null,NSMpScores);
    topEWMpScore = Math.max.apply(null,EWMpScores);

    // count HCPs & tops
    if      (dir == 'N' || currentdir == 'N') { 
      NHCP  += HCP[((bnum-1) * 4)];     // N
      SHCP  += HCP[((bnum-1) * 4) + 1]; // S
			if (rs[1] == topNSMpScore) {
        numtops++; if (rs[1] >= 0.97*top) {numcoldtops++;}
      }
    }
    else if (dir == 'E' || currentdir == 'E') { 
      EHCP  += HCP[((bnum-1) * 4) + 2]; // E
      WHCP  += HCP[((bnum-1) * 4) + 3]; // W
			if (rs[1] == topEWMpScore) {
        numtops++; if (rs[1] >= 0.97*top) {numcoldtops++;}
      }
    }

    NSMpScores = []; // reinitialize after 'push'
    EWMpScores = [];
    NSpairs    = [];
    EWpairs    = [];

    if (typeof rs[0] == 'number') {
      if (rs[0] >= 0) { pscore = rs[0]; nscore = ''; npos++; }
      else { nscore = -rs[0]; pscore = ''; nneg++; }
    }
    else {
      if (rs[0] == "AVE-") { pscore = ''; nscore = rs[0]; nneg++; }
      else if (rs[0] == "AVE+") { pscore = rs[0]; nscore = ''; npos++; }
      else { pscore = rs[0]; nscore = rs[0]; }
    }

    pct = (undefined !== top) ? 100 * rs[1] / top : undefined;
    psum += pct; nboards++;
  	if (oneSection) { oppsnames = pairnameLookup(p, pair_id.substr(0,section.length) + rs[2]); }
  	else            { oppsnames = pairnameLookup(p, rs[2]); }

    cname = pct >= 99 ? 'top' : pct >= 70.0 ? 'top30' : pct <= 1.0 ? 'bottom' :
      pct <= 30.0 ? 'bot30' : 'middle';

    parentjs = "gotobnum('" + parenturl + "', " + bnum + ");";

    d.write('<tr><td class="bnum" onclick="'+ parentjs + '">' + bnum + '<\/td>' + 
                '<td class="right">' + pscore + '<\/td>' + 
			          '<td class="right">' + nscore + '<\/td>' + 
			          '<td class="right">' + rs[1].toFixed(2) + '<\/td>' + 
			          '<td class="right '  + cname + '">' + ((pct === undefined) ? '' : pct.toFixed(2)) + '<\/td>');

		contr = rs[3];
    if (hasContracts) { // identify declr from contract
      if (contr.match(/P\/O/i)) { d.write('<td>' + 'Pass Out' + '<\/td>'); numPOs++; POmps += rs[1]; declr = '';}
      else if (contr == '')     { d.write('<td>' + 'Missing'  + '<\/td>'); declr = '';}
      else {
        if (contr.substr(3,1) == 'X') { // redoubled contract 4DXX N -2
          declr = contr.substr(5,1);
        } else if (contr.substr(2,1)  == 'X') { // doubled contract 3HX W -1
          declr = contr.substr(4,1);
				} else {
          declr = contr.substr(3,1);
        }
        suit = contr.substr(1,1);
        if (suit === 'N') { suitHTML = 'N'; }
        else if (suit === 'S') { suitHTML = '&spades;'; }
        else if (suit === 'H') { suitHTML = '<span class="hs">&hearts;</span>'; }
        else if (suit === 'D') { suitHTML = '<span class="ds">&diams;</span>'; }
        else if (suit === 'C') { suitHTML = '&clubs;'; }
        if (americanstyle) {
          d.write('<td>' + contr.substr(0,1) + suitHTML);
          if ( contr.substr(contr.length-3,1) === ' ' ) { 
            if ( contr.substr(contr.length-2,1) === '-' ) { 
              d.write(contr.substr(2,contr.length-2) + '<\/td>');
            }
            else {
              tricks = parseInt(contr.substr(0,1),10) + parseInt(contr.substr(contr.length-1,1),10);
              d.write(contr.substr(2,contr.length-4) + tricks + '<\/td>');
            }
          }
          else {
            d.write(contr.substr(2,contr.length-2) + ' ' + contr.substr(0,1) + '<\/td>');
          }
        }
        else {
          d.write('<td>' + contr.substr(0,1) + suitHTML + contr.substr(2,contr.length-2) + '<\/td>');
        }
      }
			// count hands played & allocate mtchpts
      if      ((declr == 'N') && (dir == 'N' || currentdir == 'N')) {nplayed++; ndeclrmps += rs[1];}
      else if ((declr == 'S') && (dir == 'N' || currentdir == 'N')) {splayed++; sdeclrmps += rs[1];}
      else if ((declr == 'E' || declr == 'W') && (dir == 'N' || currentdir == 'N')) {numdefended++; defendrmps += rs[1];}
      else if ((declr == 'E') && (dir == 'E' || currentdir == 'E')) {eplayed++; edeclrmps += rs[1];}
      else if ((declr == 'W') && (dir == 'E' || currentdir == 'E')) {wplayed++; wdeclrmps += rs[1];}
      else if ((declr == 'N' || declr == 'S') && (dir == 'E' || currentdir == 'E')) {numdefended++; defendrmps += rs[1];}

		}

    if (hasLeads) {
		  Olead = rs[3+hasContracts];
      if (Olead.length === 0) { d.write('<td><\/td>'); }
      else {
        suit = Olead.substr(0,1);
        if (suit === 'S') { suitHTML = '&spades;'; }
        else if (suit === 'H') { suitHTML = '<span class="hs">&hearts;</span>'; }
        else if (suit === 'D') { suitHTML = '<span class="ds">&diams;</span>'; }
        else if (suit === 'C') { suitHTML = '&clubs;'; }
        if (Olead.length === 2) {
          d.write('<td>' + suitHTML + Olead.substr(1,1) + '<\/td>');
        }
        else { // impossible for a BBO game!
          leadFlag = Olead.substr(2,1);
          if (leadFlag === '=') { leadClass = 'opplead'; }
          else if (leadFlag === '?') { leadClass = 'badlead'; }
          d.write('<td><span class="' + leadClass + '">' + suitHTML +
            Olead.substr(1,1) + '<\/span><\/td>');
        }
      }
    }
    d.write('<td>' + oppsnames[0] + ', ' + oppsnames[1] + '<\/td><\/tr>\n'); 
  }
  
  d.write('<\/tbody>\n');
  d.write('<\/table>\n\n');
  
  evtpct = psum / nboards;
  d.write('<p>Session: ' + evtpct.toFixed(2) + '%&nbsp;&nbsp;&nbsp;Plus Scores: ' + npos  +
    '&nbsp;&nbsp;&nbsp;Minus Scores: ' + nneg + '</p>\n');

  /* Summary table */
  if (hasContracts) {

    d.write('<table class="results">\n');
    d.write('<tr><th colspan="2">Game Summary<\/th><\/tr>\n');
    d.write('<tbody>\n');

		// Num played; #Tops; #coldTops
    d.write('<tr><td> Played ' +nboards+ ' hands.<\/td><td>#Shared Tops = ' +numtops+ '&nbsp;&nbsp;&nbsp;&nbsp;#Cold Tops = ' +numcoldtops+ '<\/td><tr>\n');

		// Num defended; Defense score
    if (numdefended > 0 ) {defscr = (100*defendrmps) / (top * numdefended);}
    else {defscr = 0;}
    cname = defscr >= 70 ? 'top' : defscr >= 60.0 ? 'top30' : defscr <= 30.0 ? 'bottom' :
      defscr <= 40.0 ? 'bot30' : 'middle';
    d.write('<tr><td> Defended ' +numdefended+ ' hands<\/td><td> Defense Score = <span class="' +cname+ '">' +defscr.toFixed(2)+ '<\/span>%<\/td><\/tr>\n');

    // PASSOUTs
    if (numPOs > 0) { // not common
      POscr  = (100*POmps) / (top * numPOs);
      cname = POscr >= 70 ? 'top' : POscr >= 60.0 ? 'top30' : POscr <= 30.0 ? 'bottom' :
        POscr <= 40.0 ? 'bot30' : 'middle';
      d.write('<tr><td> Passed Out = ' +numPOs+ ' hand(s)<\/td><td> Passout Score = <span class="' +cname+ '">' +POscr.toFixed(2)+ '<\/span>%<\/td><\/tr>\n');
    }

		// separate Player summaries
    d.write('<tr><td>&nbsp;<\/td><td>&nbsp;<\/td><\/tr>\n');
    d.write('<tr><th style="text-align: left">' +pairnames[0]+ '<\/th><th style="text-align: left">' +pairnames[1]+ '<\/th><\/tr>\n');

    // AVE HCPs & Declr score
    if (dir == 'N' || EHCP == 0) { // NS Mitchell, or stationary Howell
      aveNHCP = NHCP / nboards;
      aveSHCP = SHCP / nboards;
      d.write('<tr><td> Ave HCP = ' +aveNHCP.toFixed(2) + '<\/td><td>Ave HCP = ' +aveSHCP.toFixed(2) + '<\/td><\/tr>\n');

      if (nplayed > 0 ) {p1scr  = (100*ndeclrmps) / (top * nplayed);}
      else {p1scr = 0;}
      if (splayed > 0 ) {p2scr  = (100*sdeclrmps) / (top * splayed);}
      else {p2scr = 0;}
      cname1 = p1scr >= 70 ? 'top' : p1scr >= 60.0 ? 'top30' : p1scr <= 30.0 ? 'bottom' :
        p1scr <= 40.0 ? 'bot30' : 'middle';
      cname2 = p2scr >= 70 ? 'top' : p2scr >= 60.0 ? 'top30' : p2scr <= 30.0 ? 'bottom' :
        p2scr <= 40.0 ? 'bot30' : 'middle';
      d.write('<tr><td> declared ' +nplayed+ ' hands<\/td><td> declared ' +splayed+ ' hands<\/td><\/tr>\n');
			d.write('<tr><td> Declarer Score = <span class="'  +cname1+ '">' +p1scr.toFixed(2)+ 
	 '<\/span>%<\/td><td> Declarer Score = <span class="'  +cname2+ '">' +p2scr.toFixed(2)+ 
   '<\/span>%<\/td><\/tr>\n');

    } else if (dir == 'E') { // Mitchell EW pair
      aveEHCP = EHCP / nboards;
      aveWHCP = WHCP / nboards;
      d.write('<tr><td> Ave HCP = ' +aveEHCP.toFixed(2) + '<\/td><td>Ave HCP = ' +aveWHCP.toFixed(2) + '<\/td><\/tr>\n');

      if (eplayed > 0 ) {p1scr  = (100*edeclrmps) / (top * eplayed);}
      else {p1scr = 0;}
      if (wplayed > 0 ) {p2scr  = (100*wdeclrmps) / (top * wplayed);}
      else {p2scr = 0;}
      cname1 = p1scr >= 70 ? 'top' : p1scr >= 60.0 ? 'top30' : p1scr <= 30.0 ? 'bottom' :
        p1scr <= 40.0 ? 'bot30' : 'middle';
      cname2 = p2scr >= 70 ? 'top' : p2scr >= 60.0 ? 'top30' : p2scr <= 30.0 ? 'bottom' :
        p2scr <= 40.0 ? 'bot30' : 'middle';
      d.write('<tr><td> declared ' +eplayed+ ' hands<\/td><td> declared ' +wplayed+ ' hands<\/td><\/tr>\n');
			d.write('<tr><td> Declarer Score = <span class="'  +cname1+ '">' +p1scr.toFixed(2)+ 
	 '<\/span>%<\/td><td> Declarer Score = <span class="'  +cname2+ '">' +p2scr.toFixed(2)+ 
   '<\/span>%<\/td><\/tr>\n');

    // Player summaries for each of 3 possible Howell seating scenarios
    } else if (dir == '' && EHCP != 0) { // Howell, not stationary
      // case 1 - p1 sat N+E; p2 sat S+W
      ave1HCP = (NHCP+EHCP) / nboards;
      ave2HCP = (SHCP+WHCP) / nboards;
			d.write('<tr><th style="text-align: left">sitting N+E<\/th><th style="text-align: left">sitting S+W<\/th><\/tr>\n');
      d.write('<tr><td> Ave HCP = ' +ave1HCP.toFixed(2) + '<\/td><td>Ave HCP = ' +ave2HCP.toFixed(2) + '<\/td><\/tr>\n');

      p1numplayed = nplayed + eplayed;
      if (nplayed > 0 || eplayed > 0) {p1scr  = (100*(ndeclrmps+edeclrmps)) / (top * (nplayed+eplayed));}
      else {p1scr = 0;}
      p2numplayed = splayed + wplayed;
      if (splayed > 0 || wplayed > 0) {p2scr  = (100*(sdeclrmps+wdeclrmps)) / (top * (splayed+wplayed));}
      else {p2scr = 0;}
      cname1 = p1scr >= 70 ? 'top' : p1scr >= 60.0 ? 'top30' : p1scr <= 30.0 ? 'bottom' :
        p1scr <= 40.0 ? 'bot30' : 'middle';
      cname2 = p2scr >= 70 ? 'top' : p2scr >= 60.0 ? 'top30' : p2scr <= 30.0 ? 'bottom' :
        p2scr <= 40.0 ? 'bot30' : 'middle';
      d.write('<tr><td> declared ' +p1numplayed+ ' hands<\/td><td> declared ' +p2numplayed+ ' hands<\/td><\/tr>\n');
			d.write('<tr><td> Declarer Score = <span class="'  +cname1+ '">' +p1scr.toFixed(2)+ 
	 '<\/span>%<\/td><td> Declarer Score = <span class="'  +cname2+ '">' +p2scr.toFixed(2)+ 
   '<\/span>%<\/td><\/tr>\n');

    }
    d.write('<\/tbody>\n');
    d.write('<\/table>\n\n');

	}
  d.write('<\/body><\/html>');

  d.close();
}

function playernameLookup(p, player_id) {
  var i;
  for (i=0; i < p.length; i+= 3) {
    if (p[i] === player_id) { return [p[i+1]]; }
  }
  return [''];
}

