#!/usr/local/bin/gawk -bE   

#
# Talk pages needing a {{reflist-talk}}
#
#  https://github.com/greencardamom/Reftalk
#

# The MIT License (MIT)
#
# Copyright (c) 2019-2026 by User:GreenC (at en.wikipedia.org)
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in
# all copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
# THE SOFTWARE.

BEGIN { # Bot cfg

  _defaults = "home      = /home/greenc/toolforge/reftalk/ \
               emailfp   = /home/greenc/scripts/secrets/greenc.email \
               userid    = User:GreenC \
               version   = 2.0 \
               copyright = 2026"

  asplit(G, _defaults, "[ ]*[=][ ]*", "[ ]{9,}")
  BotName = "reftalk"
  Home = G["home"]
  Engine = 3

  # Agent string format non-compliance could result in 429 (too many requests) rejections by WMF API
  Agent = BotName "-" G["version"] "-" G["copyright"] " (" G["userid"] "; mailto:" strip(readfile(G["emailfp"])) ")"

  IGNORECASE = 1

  G["dat"]    = G["home"] "dat/"
  G["static"] = G["home"] "static/"
  G["log"]    = G["home"] "log/"

  # ---- per-wiki. Everything below changes if this is not en.wikipedia ----

  G["hostname"] = "en"              # wikiget -l target
  G["domain"]   = "wikipedia.org"

  # The template the bot adds, and the page credited in its edit summaries. Both appear
  # in what readers see, so set them before running anywhere
  G["template"] = "reflist-talk"
  G["botpage"]  = "User:GreenC bot/Job 8"

  # The bot's own template, for removal - the canonical name plus every redirect that
  # resolves to it, from prop=redirects on Template:Reflist-talk. Deliberately narrower
  # than G["templates"], which covers ~108 unrelated reflist variants that are somebody
  # else's markup. [ _] because a template name takes either
  G["tplalias"] = "reflist-talk|inlineref|realist-talk|ref[ _]talk|ref-talk|reference[ _]talk" \
                  "|reflist[ _]talk|reflist-quote|reflist-section|reflist-talkpage|reflisttalk|reftalk|rlt" \
                  "|rtalk|section[ _]references|section[ _]reflist|section-ref|talk[ _]page[ _]ref" \
                  "|talk[ _]page[ _]reference|talk[ _]page[ _]reflist|talk[ _]page[ _]refs" \
                  "|talk[ _]page-reflist|talk[ _]ref|talk[ _]reference|talk[ _]references|talk[ _]reflist" \
                  "|talk[ _]refs|talk-ref|talk-reflist|talk-refs|talkpageref|talkref|talkreflist|talkrefs" \
                  "|tp[ _]ref|tp[ _]reflist|tp[ _]refs|tp-ref|tp-reflist|tp-refs|tpreflist|tref"

  # Matches the whole call, not just up to a boundary character - this is used to delete
  # text, so a pattern ending at the first "}" leaves the second one behind. The optional
  # parameter group keeps {{reflist-talk|close=yes}} matching, while requiring [}][}]
  # stops {{reflist-talk-collapsed}} (a different template) matching as a prefix
  G["tplre"] = "[{][{][ ]*(" G["tplalias"] ")[ ]*([|][^{}]*)?[}][}]"

  # Notelist-talk is a different template - it lists {{efn}} notes, not refs - but it is
  # built from the same wikitext and renders the same <div class="reflist-talk">, so it
  # is indistinguishable in the output once its box is empty. Counted here so the boxes
  # on a page can still be lined up with the calls that produced them, never removed
  G["nlalias"] = "notelist-talk|nlt|notelist[ _]talk|talk[ _]notelist|talknote|tnote"

  # Only the opening of a call - findcalls() walks the braces from here to find its end
  G["allstart"] = "[{][{][ ]*(" G["tplalias"] "|" G["nlalias"] ")[ ]*[|}]"

  # Titles already in a talk namespace, which are worked on directly rather than via
  # their Talk: page. These are the English namespace names - a different language wiki
  # needs its own (de: "Wikipedia Diskussion:|Benutzer Diskussion:")
  G["re1"]    = "^(Wikipedia talk[:]|User talk[:])"

  # ---- not normally changed ----

  G["fqdn"]     = G["hostname"] "." G["domain"]
  G["apiurl"]   = "https://" G["fqdn"] "/w/api.php?"
  G["apitries"] = 3                 # apiget() attempts. Keep low - wikiget retries internally
  G["maxlag"]   = 5
  G["apibatch"] = 500               # titles per API request. 500 is the apihighlimits ceiling

  # A rendered reference list. Matches Parsoid (class="mw-references references", what
  # /wiki/ serves and readers see) and the legacy parser (class="references"), with or
  # without JSON's backslash-escaped quotes. Do not anchor on the closing ">" - Parsoid
  # emits id=, typeof= and data-mw= attributes after the class.
  G["reflist"] = "<[ ]*ol[ ]*class[ ]*[=][ ]*[\\\\]?\"(mw-references )?references[\\\\]?\""

  # Timestamp when the program last ran. Generate via:
  #  awk -ilibrary 'BEGIN{s = "20210201"; print strftime("%s", mktime(substr(s, 1, 4) " " substr(s, 5, 2) " " substr(s, 7, 2) " 0 0 0"), 1)}'

  # 2025-09-01  (timestamp of the old all-pages file)
  G["laststamp"] = "1756717200"

  # cron-reftalk.awk writes dat/laststamp from the mtime of the list it is replacing,
  # so an automated cycle does not need this file edited by hand
  if(checkexists(G["dat"] "laststamp"))
    G["laststamp"] = strip(readfile(G["dat"] "laststamp"))

}

@include "botwiki.awk"
@include "library.awk"
@include "atools.awk"
@include "json.awk"

BEGIN {

  loadtemplates()

  main()

  exit 0

}

function main(  i,a,j,bz,sz,ez,sp,z,command,dn,bm,la,startpoint,offset,endall,bl,article,al,artblock,c,stamp,wikisrc,ls,apiname,fp) {

  # batch mode. 0 = for testing small batch or single page. 1 = for production of all-pages
  bm = 1
  
  if(bm == 0) {

    # Single page mode. Set to 0 to disable single page mode, or set to name of article
    # sp = "Wikipedia talk:Bots/Requests for approval/GreenC bot 8"
    # sp = "Hydraulic fracturing by country"
    sp = 0

    # batch size. 1000 default
    bz = 1000  

    # Start location. Set sz = "0" for first batch, "1000" for second etc..                
    sz = 130000     

    # End location. Set ez = "1000" for first batch, "2000" for second etc..
    ez = 200000

    for(z = sz + 1; z <= ez; z = z + bz) {

      if(!sp) { # batch mode

        CurTime = curtime()

        command = Exe["tail"] " -n +" z " " G["dat"] "all-pages | " Exe["head"] " -n " bz " > " G["dat"] "runpages.new"
        sys2var(command)

        dn = z "-" z + (bz - 1)
        print dn " of " ez " " CurTime >> G["log"] "batch-done"
        close(G["log"] "batch-done")
      
        if( checkexists(G["dat"] "runpages.new") ) {
          for(i=1; i <= splitn(G["dat"] "runpages.new", a, i); i++) {
            # stdErr("Processing " a[i])
            reftalk(getrendered(a[i]), a[i])
          }
        }
      }

      else {  # single page mode

        CurTime = curtime()

        reftalk(getrendered(sp), sp)
        exit 0
      }
    }
  }
  
  # Run all-pages
  #  Below method of processing all-pages (5+ million lines) is designed to minimize memory on Toolforge grid, 
  #  keep log files small, and gracefully handles frequent stops by the grid. But also works on any server.
  #   all-pages = file containing complete list of millions of article titles. See setup instructions.
  #   all-pages.done = permanent log. One line equates to 1000 articles processed.
  #   all-pages.offset = temporary log. One line equates to one article processed. This resets to 0-len with
  #                      each new 1000 block. If the bot halts mid-way through, it will pick up where left off.

  else if(bm == 1) {  

    # Establish startpoint ie. the line number in all-pages where processing will begin 

    # To manually set startpoint. Set along a 1000 boundary ending in 1 eg. 501001 OK. 501100 !OK
    # startpoint = 202001

    # To auto start where it left-off, use last entry in all-pages.done as block startpoint
    if(empty(startpoint) && checkexists(G["log"] "all-pages.done")) {
      startpoint = sys2var(Exe["tail"] " -n 1 " G["log"] "all-pages.done | " Exe["grep"] " -oE \"^[^-]*[^-]\"")

      if(startpoint ~ /endall/) {    # reached the end
        email(Exe["from_email"], Exe["to_email"], "NOTIFY: " BotName " already reached the end. Aborted run.", "")
        exit 0
      }

      if(!isanumber(startpoint)) {  # log corrupted
        email(Exe["from_email"], Exe["to_email"], "NOTIFY: " BotName " unable to restart", "")
        exit 0
      }

      CurTime = curtime()
      print CurTime " ---- Bot (re)start (" startpoint "-" startpoint + 999 ")" >> G["log"] "restart"
      close(G["log"] "restart")
    }

    # All else fails (eg. first run) start at 1
    if(empty(startpoint))
      startpoint = 1

    if (checkexists(G["dat"] "all-pages") ) {

      # Check for offset ie. bot previously halted mid-way through a block
      if (checkexists(G["log"] "all-pages.offset")) {
        offset = int(sys2var(Exe["tail"] " -n 1 " G["log"] "all-pages.offset"))
        if(offset == 0)
          offset = 1
        if(offset == 999 || offset == 1000)
          offset = 998
        removefile2(G["log"] "all-pages.offset")
      }
      else
        offset = 1

      # Iterate through all-pages creating blocks of 1000 articles each
      for(bl = startpoint; bl > 0; bl += 1000) {

        # Retrieve a 1000 block from all-pages - unix tail/head is most efficient 
        artblock = sys2var(Exe["tail"] " -n +" bl " " G["dat"] "all-pages | " Exe["head"] " -n 1000")

        # Reached the end of all-pages?
        if(length(artblock) < 1000)
          endall = 1

        # Log the block at all-pages.done
        CurTime = curtime()
        print bl "-" bl+999 " " CurTime >> G["log"] "all-pages.done"
        close(G["log"] "all-pages.done")

        c = splitn(artblock "\n", article)

        # Timestamps for the whole block, then wikitext for those that pass, 500 titles
        # a request instead of one request per article
        batchstamps(article, offset, c, stamp)
        batchcontent(article, offset, c, stamp, wikisrc)

        # Iterate through the 1..1000 individual articles in artblock
        for(al = offset; al <= c; al++) {

          # Log to offset file
          print al >> G["log"] "all-pages.offset"
          close(G["log"] "all-pages.offset")

          # Log debug file (optional)
          # print bl "-" bl+999 " " al >> G["log"] "all-pages.debug"
          # close(G["log"] "all-pages.debug")

          apiname = apititle(article[al])

          # Skip if page has not been edited since last time bot ran
          ls = stamp[apiname]
          if(!empty(ls) && ls != 0) {
            if( int(ls) < int(G["laststamp"])) {
              continue
            }
          }
          else { # No talk page, or the request failed
            print "Warning laststamp: missing talk page (" apiname ") ---- " CurTime >> G["log"] "syslog"
            close(G["log"] "syslog")
            continue
          }

          # A title absent from wikisrc means its request failed. Skipping silently
          # would drop the article for good - the block is already marked done
          if(!(apiname in wikisrc)) {
            print "Warning batchcontent: no content for (" apiname ") ---- " CurTime >> G["log"] "syslog"
            close(G["log"] "syslog")
            continue
          }

          # Without a <ref> nothing can render a reference list, so reftalk() would
          # abort on HTML that has not been fetched yet. A page carrying the template
          # but no <ref> is the other case worth the fetch: every template on it is
          # orphaned, which is what archiving a section leaves behind
          fp = wikisrc[apiname]
          if(index(fp, "<ref") == 0 && !match(fp, G["tplre"]))
            continue

          # Run bot on given article title
          reftalk(getrendered(article[al]), article[al], fp)
        }

        # Successful completion of 1000 articles, clear offset file
        removefile2(G["log"] "all-pages.offset")
        offset = 1
 
        # Reached end of all-pages, quit
        if(endall) {
          print "endall" >> G["log"] "all-pages.done"
          break
        }
      }
    }
    email(Exe["from_email"], Exe["to_email"], "NOTIFY: " BotName " has completed processing all articles!", "")
  }
}

#
# Log timestamp
#
#  strftime() rather than forking date - this runs per section on every edited page
#
function curtime() {

  return strftime("%Y%m%d-%H:%M:%S")

}

#
# Determine if there is a missing reflist template anywhere on the page
#
#  wikihtml is the rendered page, as the raw action=parse JSON from getrendered().
#  It is used only to count rendered reference lists, so the JSON is never parsed -
#  G["reflist"] tolerates JSON's escaped quotes and matches the markup either way.
#
function reftalk(wikihtml, wikiname, wikisource, depth,   tfp,i,j,k,l,t,fp) {

  # A failed request or an API error body carries no rendered output at all, which reads
  # as every template on the page being dead. Bail out rather than act on it
  if(empty(wikihtml) || index(wikihtml, "\"text\":") == 0) {
    CurTime = curtime()
    print wikiname " ---- " CurTime " ---- no rendered HTML from API, page skipped" >> G["log"] "error"
    close(G["log"] "error")
    return 0
  }

  tfp = stripwikicomments(wikihtml)
  j = gsub(G["reflist"], "", tfp)

  # batchcontent() already has it in the all-pages path; single page mode does not
  if(!empty(wikisource))
    fp = wikisource
  else
    fp = sys2var(Exe["wikiget"] " -w " shquote(apititle(wikiname)) )

  # Empty refs come out first and on their own edit. Taking them out changes what the
  # page renders, so the add and orphan decisions below cannot be made against markup
  # read before the removal - the page is re-read once instead of reasoned about. Only
  # pages that actually had one pay for the extra render, and depth caps the cycle at one
  if(depth == 0 && stripemptyrefs(wikiname, fp) > 0)
    return reftalk(getrendered(wikiname), wikiname, "", 1)

  tfp = stripnowikicom(fp)
  t = gsub(G["templates"], "", tfp)

  if(j == 0 && t == 0)   # nothing rendered and nothing declared
    return 0

  if(t < j) {
    addreftalk(fp, wikiname)
    return 1
  }

  # Orphans are read off the rendered output rather than inferred from t > j, so a page
  # carrying a dead template can be caught even when the counts balance. The index() is
  # only a prefilter - the template's stylesheet puts the class in the HTML either way
  if(index(wikihtml, "reflist-talk") > 0)
    return findorphans(wikihtml, fp, wikiname, j)

  return 0

}

#
# Delete the bot's templates that rendered nothing
#
#  The template emits <div class="reflist-talk"> once per call, holding a list only when
#  it had something to list. That box is the unit, not the about="#mwtNN" marker naming
#  the template: Parsoid puts the marker on the first element a transclusion produces,
#  which is usually the stylesheet, so most boxes carry no marker at all.
#
#  Boxes come back in document order and are matched to the wikitext by position, which
#  the counts have to agree on first. Only a reordering that moved a dead call onto a
#  live one's position could mislead it, since what gets removed is a set of positions
#  and a set is unchanged by reversing it.
#
#  Only the bot's own aliases are ever removed - G["templates"] carries ~109 names and the
#  others are somebody else's markup, left alone even when orphaned
#
function findorphans(wikihtml, wikisource, wikiname, j,   s, n, i, r, dpos, dead, nlive,
                     ntpl, cs, cl, cm, out, prev, pre, removed, summary) {

  CurTime = curtime()

  n    = 0
  s    = wikihtml
  dpos = 0

  while(match(s, /[<]div class=[\\]?"reflist-talk[\\]?"/)) {

    dpos += RSTART + RLENGTH - 1
    s = substr(s, RSTART + RLENGTH)

    r = boxhaslist(substr(wikihtml, dpos + 1))
    if(r < 0) {
      # -2 is a box with its title outside it, which happens when the call sits inline on
      # an indented line: the parser cannot put a div inside that, so it closes the div
      # empty and hoists the real output - list included - out as siblings. Reading the
      # div alone would call a working template an orphan
      print wikiname " ---- " CurTime " ---- orphan skipped: " (r == -2 ? "output hoisted out of its box" : "unterminated output box") >> G["log"] "error"
      close(G["log"] "error")
      return 0
    }

    n++
    dead[n] = (r == 0)
  }

  if(n == 0)
    return 0

  ntpl = findcalls(wikisource, cs, cl, cm)

  # One wikitext call per box, counting both families since both render one - otherwise
  # the two cannot be lined up by position at all. A template inside <nowiki> or a
  # comment, or one arriving through another transclusion, lands here and is left alone.
  # Unlogged: {{sources-talk}} and kin wrap reflist-talk, so fewer calls than boxes is
  # normal on 500+ pages - an orphan inside one of those wrappers is never cleaned
  if(ntpl != n)
    return 0

  nlive = 0
  for(i = 1; i <= n; i++)
    if(!dead[i])
      nlive++

  # Guards against the markup this reads having changed under us. More boxes holding a
  # list than the page renders is impossible. Missing cite_note only means the markup
  # moved if something on the page actually cites: a page citing nothing renders empty
  # lists with no cite_note, and those boxes are orphans rather than a broken predicate.
  # cite_ref is the inline marker's own anchor - "mw-ref" would match inside mw-references
  if(nlive > j || (j > 0 && index(wikihtml, "cite_note") == 0 && index(wikihtml, "cite_ref") > 0)) {
    print wikiname " ---- " CurTime " ---- orphan skipped: " nlive " live of " n " boxes, " j " rendered" >> G["log"] "error"
    close(G["log"] "error")
    return 0
  }

  removed = 0
  out     = ""
  prev    = 1

  for(i = 1; i <= ntpl; i++) {

    pre  = substr(wikisource, prev, cs[i] - prev)
    prev = cs[i] + cl[i]

    # A dead notelist-talk box is somebody else's orphan - it still has to be walked past
    # so the positions stay aligned, but it is never the one removed
    if(dead[i] && cm[i]) {
      # Take the newlines addreftalk() inserted with it, longest first, so the spacing
      # around the call closes up rather than leaving a gap
      if(!sub(/[\n][\n]$/, "", pre))
        sub(/[\n]$/, "", pre)
      removed++
    }
    else
      pre = pre substr(wikisource, cs[i], cl[i])

    out = out pre
  }

  wikisource = out substr(wikisource, prev)

  if(removed == 0)
    return 0

  print wikiname " ---- " CurTime " ---- orphan removed: " removed " of " n " boxes, " j " rendered" >> G["log"] "syslog"
  close(G["log"] "syslog")

  summary = "Remove orphaned {{[[Template:" G["template"] "|" G["template"] "]]}} (via [[" G["botpage"] "|" BotName "]] bot)"
  upload(wikisource, apititle(wikiname), summary, G["log"], BotName, G["hostname"])

  return 1

}

#
# Locate every call of either family, in document order
#
#  Fills cs/cl with the start and length of each call and cm with 1 when it is one of
#  ours. Brace-balanced rather than a regex: a parameter can hold whole templates, as
#  {{reflist-talk|refs=<ref>{{Citation |...}}</ref>}} does on 146 talk pages, and a
#  pattern that stops at the first "}}" would measure those calls short
#
function findcalls(src, cs, cl, cm,   n, pos, s, len, hit, nm, k, ncom, comstart, comend, incom) {

  ncom = commentspans(src, comstart, comend)

  n   = 0
  pos = 1
  s   = src

  while(match(s, G["allstart"])) {

    pos += RSTART - 1
    s    = substr(s, RSTART)

    len = balancedlen(substr(s, 1, 32768))
    if(len == 0)      # never closed within reach - leave the page alone
      return -1

    # Template:Reflist-talk ships boilerplate that names the template inside an HTML
    # comment, on 399 talk pages. Those names render nothing, so counting them would
    # leave more calls than boxes and strand the page
    incom = 0
    for(k = 1; k <= ncom; k++) {
      if(pos >= comstart[k] && pos < comend[k]) {
        incom = 1
        break
      }
    }
    if(incom) {
      pos += len
      s    = substr(s, len + 1)
      continue
    }

    hit = substr(s, 1, len)
    nm  = hit
    sub(/^[{][{][ ]*/, "", nm)
    if(index(nm, "|") > 0)
      nm = substr(nm, 1, index(nm, "|") - 1)
    else
      sub(/[}][}]$/, "", nm)
    gsub(/_/, " ", nm)
    nm = tolower(strip(nm))

    n++
    cs[n] = pos
    cl[n] = len
    cm[n] = (nm ~ "^(" G["tplalias"] ")$")

    pos += len
    s    = substr(s, len + 1)
  }

  return n

}

#
# Start and end offset of every HTML comment in src, as cs[n]/ce[n]. Returns the count
#
#  One patsplit() pass rather than repeated index() scans, so a page thick with comments
#  does not turn this into a quadratic walk. An unclosed comment runs to end of text,
#  which is what the parser does with it too
#
function commentspans(src, cs, ce,   ntok, tok, sep, i, pos, n, open) {

  ntok = patsplit(src, tok, /<[!][-][-]|[-][-]>/, sep)
  pos  = length(sep[0]) + 1
  n    = 0
  open = 0

  for(i = 1; i <= ntok; i++) {
    if(tok[i] == "<!--") {
      if(!open) {
        open = 1
        cs[++n] = pos
      }
    }
    else if(open) {
      open  = 0
      ce[n] = pos + length(tok[i])
    }
    pos += length(tok[i]) + length(sep[i])
  }

  if(open)
    ce[n] = length(src) + 1

  return n

}

#
# Length of the brace-balanced call starting at the front of s, 0 if it never closes
#
function balancedlen(s,   ntok, tok, sep, i, d, len) {

  ntok = patsplit(s, tok, /[{][{]|[}][}]/, sep)
  d    = 0
  len  = length(sep[0])

  for(i = 1; i <= ntok; i++) {
    len += 2
    if(tok[i] == "{{")
      d++
    else {
      d--
      if(d == 0)
        return len
    }
    len += length(sep[i])
  }

  return 0

}

#
# Did this rendered box produce a list - 1 yes, 0 no, -1 the box never closed
#
#  cite_note is the test, not mw-references: a colwidth= orphan still emits an empty
#  mw-references-columns wrapper, which would otherwise read as a live list. Boxes run to
#  80k on a busy page, so the walk is one patsplit() pass rather than a bounded window
#
function boxhaslist(win,   ntok, tok, sep, i, d, title) {

  ntok = patsplit(win, tok, /[<]div[ >]|[<][\/]div[ ]*[>]/, sep)

  if(index(sep[0], "cite_note"))
    return 1
  if(index(sep[0], "reflist-talk-title"))
    title = 1

  d = 1
  for(i = 1; i <= ntok; i++) {
    if(substr(tok[i], 1, 2) == "</")
      d--
    else
      d++
    if(d == 0)
      return (title ? 0 : -2)
    if(index(sep[i], "cite_note"))
      return 1
    if(index(sep[i], "reflist-talk-title"))
      title = 1
  }

  return -1

}

#
# stripemptyrefs() - take every empty <ref></ref> off the page, uploading if any came out
#
#  Returns the number removed. Unnamed only: <ref name="x"></ref> reuses a definition
#  elsewhere and is left alone. Looped because they nest - <ref><ref></ref></ref> leaves
#  the outer pair empty and adjacent, and gsub never rescans what it has passed. Text
#  inside a comment or <nowiki> is copied through untouched: it renders nothing, and is
#  usually someone quoting the syntax rather than a stray tag.
#
#  "Cite your sources:" immediately before one is the label from the edit page's own
#  Edittools panel, pasted in by someone who copied the page instead of the edit box -
#  the empty pair is that panel's ref button. Taken out together, since removing the
#  tag alone leaves the label stranded in the discussion. Neither half is safe to match
#  on its own: both are ordinary things to write on a talk page
#
function stripemptyrefs(wikiname, wikisource,   re, labelre, src, out, chunk, n, nlab, tot, tlab, summary) {

  re      = "[<][ ]*ref[ ]*[>][ \t\n]*[<][ ]*[/][ ]*ref[ ]*[>]"
  labelre = "Cite your sources[:][ \t\n]*" re
  src     = wikisource
  out     = ""
  tot     = 0
  tlab    = 0

  while(match(src, /[<][!][-][-]|[<][ ]*nowiki[ ]*[^>]*[>]/)) {

    chunk = substr(src, 1, RSTART - 1)
    do {
      nlab = gsub(labelre, "", chunk)
      n    = nlab + gsub(re, "", chunk)
      tot  += n
      tlab += nlab
    } while(n > 0)

    out = out chunk
    src = substr(src, RSTART)

    # Copy the protected run through as it stands, opener to closer. An unterminated one
    # protects the rest of the page, which is what the parser does with it too
    if(src ~ /^[<][!][-][-]/) {
      if(!match(src, /[-][-][>]/)) {
        out = out src
        src = ""
        break
      }
    }
    else {
      if(!match(src, /[<][ ]*[/][ ]*nowiki[ ]*[>]/)) {
        out = out src
        src = ""
        break
      }
    }

    out = out substr(src, 1, RSTART + RLENGTH - 1)
    src = substr(src, RSTART + RLENGTH)
  }

  do {
    nlab = gsub(labelre, "", src)
    n    = nlab + gsub(re, "", src)
    tot  += n
    tlab += nlab
  } while(n > 0)

  out = out src

  if(tot == 0)
    return 0

  summary = "Remove " tot " empty ref tag" (tot > 1 ? "s" : "") \
            (tlab ? " and pasted edit-toolbar text" : "") " (via [[" G["botpage"] "|" BotName "]] bot)"
  upload(out, apititle(wikiname), summary, G["log"], BotName, G["hostname"])

  return tot

}

#
# splitlevel2() - break a level-1 umbrella into the level-2 sections trapped under it
#
#  Parts land in a[] in order, the first holding the level-1 heading and whatever text
#  precedes the first level-2. Headings deeper than two stay inside their parent, which
#  is how MediaWiki hands a section its own subsections. Concatenating a[1..n] rebuilds
#  the input byte for byte, so a part that nothing was added to is returned untouched
#
function splitlevel2(blob, a,   n, i, nl, line, first) {

  nl = split(blob, line, "\n")
  n  = 1
  a[1] = ""
  first = 1

  for(i = 1; i <= nl; i++) {
    if(i > 1 && line[i] ~ /^[=][=][^=].*[=][=][ \t]*$/) {
      n++
      a[n]  = ""
      first = 1
    }
    a[n]  = a[n] (first ? "" : "\n") line[i]
    first = 0
  }

  # put back the newline that split() took off the end of each part but the last
  for(i = 1; i < n; i++)
    a[i] = a[i] "\n"

  return n

}

#
# parttitle() - the heading a split part sits under, or fallback when it has none
#
function parttitle(part, fallback,   a, t) {

  split(part, a, "\n")
  t = a[1]

  if(t !~ /^[ \t]*[=]+.*[=]+[ \t]*$/)
    return fallback

  gsub(/^[ \t]*[=]+[ \t]*|[ \t]*[=]+[ \t]*$/, "", t)

  return empty(t) ? fallback : t

}

#
# sectionadd() - append the template to one section, when that section needs one
#
#  res["text"] is the section, with the template on the end if it qualified, and comes
#  back unchanged if it did not. res["added"] says which happened, res["title"] is the
#  heading the edit summary should point at - not always the one the caller passed, as a
#  transcluded section carries a different name in the wikitext than the TOC reports
#
function sectionadd(sectext, title, res,   a, i, mid, sbare, tail) {

  res["text"]  = sectext
  res["title"] = title
  res["added"] = 0

  sbare = stripnowikicom(sectext)

  if(!match(sbare, /[<][ ]*ref[ ]*/) || !match(sbare, /[<][ ]*[\/][ ]*ref[ ]*[>]/) || match(sbare, G["templates"]))
    return 0

  # A part from splitlevel2() carries the newline that separated it from the section
  # below. Set that aside before appending or the template lands hard against the next
  # heading, which stops the heading rendering, and the blank lines stack up in front
  # of it. Put it back after, so the spacing between sections is left as it was. A
  # section straight from the API has no trailing newline, so this does nothing to it
  tail = ""
  if(match(sectext, /[\n][ \t\n]*$/)) {
    tail    = substr(sectext, RSTART)
    sectext = substr(sectext, 1, RSTART - 1)
  }

  # Determine if line-break needed between body of text and template
  i = splitn(sectext, a)
  if(empty(a[i]))
    mid = ""
  else
    mid = "\n"

  res["text"]  = sectext mid "\n{{" G["template"] "}}" tail
  res["added"] = 1

  # mis-match caused by transclusions
  if(!match(sectext, "[=]{1,3}[ ]*" regesc3(title))) {
    res["title"] = strip(a[1])
    gsub(/^[=]{1,3}[ ]*|[ ]*[=]{1,3}$/, "", res["title"])
  }

  # remove any "[[" and "]]" in title#sectionname otherwise it renders incorrectly
  gsub(/([[]{2}|[]]{2})/, "", res["title"])

  return 1

}

#
# Go through each section checking for the canidate 
#
function addreftalk(wikisource, wikiname,    jsoninTOC,jsonaTOC,arrTOC,jsoninSecW,jsonaSecW,arrSecW,s,a,mid,i,out,summary,edcnt,origWS,origSec,apiname,b,origAll,part,nparts,res,newtitle,nadd,p) {

  origAll = wikisource

  if(wikiname !~ G["re1"])
    apiwikiname = "Talk:" wikiname
  else 
    apiwikiname = wikiname

  # Get index of sections, then step through each one looking for a missing {{relist}} in the content

  jsoninTOC = apiget(G["apiurl"] "action=parse&page=" urlencodeawk(apiwikiname) "&prop=sections&format=json&formatversion=2&maxlag=" G["maxlag"])

  if( query_json(jsoninTOC, jsonaTOC) >= 0) {

    # awkenough_dump(jsonaTOC, "jsonaTOC")
    # jsona["parse","sections","2","line"]=Please do not "correct" the statement about universal donors

    splitja(jsonaTOC, arrTOC, 3, "line")

    for(s in arrTOC) {

      if(jsonaTOC["parse","sections",s,"toclevel"] != 1) continue # skip if not a 1st level section ie. == <section> == 

      jsoninSecW = apiget(G["apiurl"] "action=query&prop=revisions&rvprop=content&rvslots=main&rvlimit=1&titles=" urlencodeawk(apiwikiname) "&rvsection=" s "&format=json&formatversion=2&maxlag=" G["maxlag"])

      if( query_json(jsoninSecW, jsonaSecW) >= 0) {

        # awkenough_dump(jsonaSecW, "jsonaSecW")
        # jsona2["query","pages","1","revisions","1","slots","main","content"]=

        splitja(jsonaSecW, arrSecW, 5, "content")

        # print "title   = " arrTOC[s]
        # print "content = " arrSecW["1"]

        CurTime = curtime()

        # stripemptyrefs() has already taken every empty <ref></ref> off the page, so
        # what is left here is a section with real references
        origSec = arrSecW["1"]

        # A level-1 heading umbrellas every level-2 beneath it, so the API hands the lot
        # back as one section. Split it and treat each level-2 as the section it would
        # have been without the stray heading - anything deeper stays inside its parent,
        # the way MediaWiki gives a section its own subsections
        splitn(origSec "\n", b)
        if(b[1] ~ /[^=][=]$/)
          nparts = splitlevel2(origSec, part)
        else {
          nparts = 1
          part[1] = origSec
        }

        out  = ""
        nadd = 0

        for(p = 1; p <= nparts; p++) {
          if(sectionadd(part[p], (p == 1 ? arrTOC[s] : parttitle(part[p], arrTOC[s])), res))
            newtitle[++nadd] = res["title"]
          out = out res["text"]
        }

        if(nadd == 0)
          continue

        # gsubs() replaces every occurrence of origSec in the whole page, not just the
        # section it came from, so identical sections all get one. Harmless when they
        # genuinely match, wrong if only one of them qualified. The fix is the orphan
        # path's: splice by offset into wikisource rather than match on section text
        origWS = wikisource
        wikisource = gsubs(origSec, out, wikisource)
        if(origWS == wikisource) {
          print wikiname " ---- " CurTime " ---- gsubs() failure" >> G["log"] "error"
          continue
        }

        edcnt += nadd

        for(p = 1; p <= nadd; p++) {
          if(empty(summary))
            summary = "{{[[Template:" G["template"] "|" G["template"] "]]}} to [[" urlencodeawk(apiwikiname) "#" urlencodeawk(newtitle[p]) "|#" newtitle[p] "]]"
          else
            summary = summary " and [[" urlencodeawk(apiwikiname) "#" urlencodeawk(newtitle[p]) "|#" newtitle[p] "]]"
        }
      }
    }
  }

  if(summary) {

    if(length(summary) > 400) {  # Exceeds limit see Help:Edit_summary#The_500-character_limit
      if(edcnt > 1)
        summary = "Add " edcnt " {{[[Template:" G["template"] "|" G["template"] "]]}}"
      else
        summary = "Add 1 {{[[Template:" G["template"] "|" G["template"] "]]}}"
    }
    else {
      if(edcnt > 1)
        summary = "Add " edcnt " " summary
      else
        summary = "Add " summary
    }

    summary = summary " (via [[" G["botpage"] "|" BotName "]] bot)"

    # Nothing replaced means nothing to save. Skips the null edit, and keeps a page whose
    # wikitext arrived unusable from being written back over itself
    if(wikisource != origAll)
      upload(wikisource, apiwikiname, summary, G["log"], BotName, G["hostname"])

  }
}

#
# Load ~static/templates into G["templates"] - if a template is found, assume it has a ref
#  To create the templates file see 0README in ~static
#
function loadtemplates(  i,a,n,respace) {

  if(!checkexists(G["static"] "templates")) {
    stdErr(BotName ": missing template list: " G["static"] "templates")
    exit 1
  }

  # MediaWiki reads a space and an underscore in a template name as the same character,
  # so {{reflist talk}} and {{reflist_talk}} are one template. Matching only what the
  # list literally says misses the other spelling, and the page then looks to have no
  # template on it - which is an add on top of the one already there
  for(i = 1; i <= splitn(G["static"] "templates", a, i); i++) {
    respace = regesc3(a[i])
    gsub(/[ _]/, "[ _]", respace)
    G["templates"] = G["templates"] "|" respace "|" "template[:]" respace
    n++
  }

  # An empty list leaves an alternation with an empty branch, which matches at every
  # position and turns the gsub() in reftalk() into a crawl rather than an error
  if(n == 0) {
    stdErr(BotName ": empty template list: " G["static"] "templates")
    exit 1
  }

  gsub(/^[|]|[|]$/, "", G["templates"])

  # The trailing [|}\n] is load bearing. Without it a short entry matches as a prefix -
  # "St" hit {{strong}}, {{stack}}, {{status}}; "Reference" hit {{references}}, which is
  # a redirect to Template:Unreferenced and not a reference list at all. Every such hit
  # inflates the template count, which silently suppresses adding a needed template and
  # can open the orphan branch on a page that is perfectly healthy
  G["templates"] = "([{][{][ \\n]*[ ]*(" G["templates"] ")[ ]*[|}\\n])|([<][ ]*references)"

}

#
# Convert a date-eight (20120101) to Unix timestamp (UTC)
#
function d82unix(s) {
  return strftime("%s", mktime(substr(s, 1, 4) " " substr(s, 5, 2) " " substr(s, 7, 2) " 0 0 0"), 1)
}

#
# apititle() - the page reftalk actually operates on
#
#  A mainspace article is checked via its Talk: page; a title that is already a talk
#  page (G["re1"]) is used as-is.
#
function apititle(wikiname) {

  if (wikiname !~ G["re1"])
    return "Talk:" wikiname

  return wikiname
}

#
# getrendered() - rendered HTML for a page, as the raw action=parse JSON response
#
#  Replaces scraping https://en.wikipedia.org/wiki/<title>, which broke when enwiki
#  switched page views to Parsoid: the old markup <ol class="references"> no longer
#  appears there, so every page counted zero reference lists and reftalk() aborted
#  early on all of them. Asking action=parse for parsoid=1 gets the same rendering
#  readers see, through wikiget's OAuth and Toolforge proxy.
#
#  It also removes a failure mode: a missing page is a 404 on /wiki/, which http2var()
#  cannot distinguish from a network failure and retries for ~31 minutes. The Action
#  API answers a missing page with HTTP 200 and an error body.
#
function getrendered(wikiname) {

  return apiget(G["apiurl"] "action=parse&page=" urlencodeawk(apititle(wikiname)) "&prop=text&format=json&formatversion=2&parsoid=1&maxlag=" G["maxlag"])
}

#
# apiget() - send an API request and return the raw response
#
#  Routes through wikiget -U: OAuth credentials and the Toolforge proxy, instead of
#  wget against the public Varnish tier. wikiget absorbs maxlag and retries internally,
#  so keep the retry count here low - it is a second line of defense, not the first.
#
#  Returns "" if every attempt failed. Callers must handle that; note the Action API
#  answers a missing page with HTTP 200 and "missing":true, so "" means a real failure.
#
function apiget(url, tries,   i, res) {

  if (empty(tries))
    tries = G["apitries"]

  for (i = 1; i <= tries; i++) {
    res = sys2var(Exe["wikiget"] " -l " G["hostname"] " -U " shquote(url))
    if (!empty(res))
      return res
    if (i < tries)
      sleep(5, "unix")
  }

  return ""
}

#
# jsonunesc() - decode a JSON string body
#
#  Escaped quotes are real in this data: one 5000-row response starting at "\"" held
#  475 of them, in titles like "\"&\"". \uXXXX and \\ were not observed with
#  formatversion=2 (non-ASCII comes back as literal UTF-8) but are decoded anyway
#  rather than trusted not to appear.
#
#  Single left-to-right pass: a naive sequence of gsub() calls mis-handles runs like
#  \\" where the backslash is itself escaped. Guarded by a fast path, since the large
#  majority of titles contain no backslash at all.
#
function jsonunesc(s,   out, i, c, n) {

        if (index(s, "\\") == 0)
          return s

        n = length(s)
        for (i = 1; i <= n; i++) {
          c = substr(s, i, 1)
          if (c == "\\" && i < n) {
            i++
            c = substr(s, i, 1)
            if (c == "n") c = "\n"
            else if (c == "t") c = "\t"
            else if (c == "r") c = "\r"
            else if (c == "b") c = "\b"
            else if (c == "f") c = "\f"
            else if (c == "u") {
              c = jsonu8(substr(s, i + 1, 4))
              i += 4
            }
            # \" \\ \/ and anything else stand for themselves
          }
          out = out c
        }

        return out
}

#
# jsonu8() - one \uXXXX escape (4 hex digits) to UTF-8
#
#  Surrogate pairs are not joined: a non-BMP character arrives as two escapes and each
#  half converts on its own. Not reachable with formatversion=2, which sends literal
#  UTF-8 - this exists so an unexpected escape degrades instead of corrupting silently.
#
function jsonu8(hex,   cp) {

        cp = strtonum("0x" hex)
        if (cp < 0x80)
          return sprintf("%c", cp)
        if (cp < 0x800)
          return sprintf("%c%c", 0xC0 + int(cp / 64), 0x80 + (cp % 64))

        return sprintf("%c%c%c", 0xE0 + int(cp / 4096), 0x80 + int((cp % 4096) / 64), 0x80 + (cp % 64))
}

#
# batchstamps() - last-revision timestamps for a range of articles
#
#  Fills stamp[] keyed by talk title: a unix timestamp at day resolution, or 0 when the
#  talk page does not exist.
#
#  A title absent from stamp[] means the request failed. The caller must treat that as
#  "skip", never as "no talk page": a skipped article is never revisited, since the
#  block is already marked done in all-pages.done.
#
function batchstamps(article, first, last, stamp,   i, j, n, q, jsonin, jsona, id, t, ts, k) {

  delete stamp

  for (i = first; i <= last; i += G["apibatch"]) {

    q = ""
    n = 0
    for (j = i; j < i + G["apibatch"] && j <= last; j++) {
      if (empty(article[j])) continue
      q = q (empty(q) ? "" : "|") urlencodeawk(apititle(article[j]), "rawphp")
      n++
    }
    if (n == 0) continue

    jsonin = apiget(G["apiurl"] "action=query&prop=revisions&titles=" q "&rvprop=timestamp&format=json&formatversion=2&maxlag=" G["maxlag"])
    if (empty(jsonin)) continue

    delete jsona
    if (query_json(jsonin, jsona) < 0) continue

    for (k = 1; ; k++) {
      id = "query" SUBSEP "pages" SUBSEP k
      if (! ((id SUBSEP "title") in jsona)) break
      t = jsona[id SUBSEP "title"]
      ts = jsona[id SUBSEP "revisions" SUBSEP 1 SUBSEP "timestamp"]
      if (empty(ts))
        stamp[t] = 0
      else
        stamp[t] = d82unix(gsubi("[-]", "", substr(ts, 1, 10)))
    }
  }
}

#
# batchcontent() - talk page wikitext for the articles that passed the timestamp filter
#
#  A response is capped at 12 MiB: measured 2026-12-16, 500 featured articles in one request
#  returned content for 172. The pages past the cap arrive without "content", and the
#  response carries "continue". The same request is sent again with those values until no
#  "continue" remains.
#
#  A title that never receives content is left out of content[], so the caller logs it.
#  Before this, such a title got "" and was skipped as a page with no <ref>.
#
function batchcontent(article, first, last, stamp, content,   i, j, n, q, url, cont, jsonin, t, ls, want, nw) {

  delete content

  nw = 0
  for (j = first; j <= last; j++) {
    if (empty(article[j])) continue
    t = apititle(article[j])
    ls = stamp[t]
    if (empty(ls) || ls == 0) continue
    if (int(ls) < int(G["laststamp"])) continue
    want[++nw] = t
  }

  for (i = 1; i <= nw; i += G["apibatch"]) {

    q = ""
    n = 0
    for (j = i; j < i + G["apibatch"] && j <= nw; j++) {
      q = q (empty(q) ? "" : "|") urlencodeawk(want[j], "rawphp")
      n++
    }
    if (n == 0) continue

    url = G["apiurl"] "action=query&prop=revisions&rvprop=content&rvslots=main&titles=" q "&format=json&formatversion=2&maxlag=" G["maxlag"]
    cont = ""

    while (1) {

      jsonin = apiget(url cont)
      if (empty(jsonin)) break

      # A part that adds no page means the API makes no progress. Stop, and do not loop
      if (contentpart(jsonin, content) == 0) break

      cont = apicontinue(jsonin)
      if (empty(cont)) break
    }
  }
}

#
# contentpart() - add the pages of one API response that carry wikitext to content[]
#
#  Returns the number of pages added. A page without "content" is past the size cap, or an
#  earlier part delivered it. Either way it is left alone.
#
function contentpart(jsonin, content,   nc, parts, k, t, rest, raw, added) {

  added = 0

  # split() on the title key bounds each element to one page: a literal "title":" in
  # wikitext arrives escaped as \"title\":\" and cannot be mistaken for structure
  nc = split(jsonin, parts, /"title":"/)

  for (k = 2; k <= nc; k++) {

    if (! match(parts[k], /^(\\.|[^"\\])*"/)) continue
    t = jsonunesc(substr(parts[k], 1, RLENGTH - 1))
    rest = substr(parts[k], RLENGTH + 1)

    # "contentmodel" and "contentformat" precede it but do not match "content":"
    if (! match(rest, /"content":"(\\.|[^"\\])*"/)) continue
    if (t in content) continue

    raw = substr(rest, RSTART + 11, RLENGTH - 12)
    if (index(raw, "<ref") == 0)
      content[t] = ""
    else
      content[t] = jsonunesc(raw)

    added++
  }

  return added
}

#
# apicontinue() - the "continue" object of an API response, as URL parameters
#
#  Returns "&rvcontinue=..&continue=.." or "" when the response is complete. The object
#  cannot be confused with wikitext: an unescaped "continue":{ cannot occur inside a JSON
#  string.
#
function apicontinue(jsonin,   obj, pair, p, out) {

  if (! match(jsonin, /"continue":\{[^}]*\}/))
    return ""

  obj = substr(jsonin, RSTART + 12, RLENGTH - 13)
  out = ""

  while (match(obj, /"[^"]*":"[^"]*"/)) {
    pair = substr(obj, RSTART + 1, RLENGTH - 2)
    obj = substr(obj, RSTART + RLENGTH)
    p = index(pair, "\":\"")
    out = out "&" substr(pair, 1, p - 1) "=" urlencodeawk(substr(pair, p + 3), "rawphp")
  }

  return out
}

