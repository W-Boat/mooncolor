-- Upstream challenge text helpers are unused by our Chinese interface.
return {translate=function(text)return text end,ngettext=function(one,many,n)return n==1 and one or many end}
