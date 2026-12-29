
#IfWinActive ahk_class CabinetWClass

; Middle click -> Ctrl + click, in Explorer
MButton::
SendInput, {Ctrl down}{LButton}{Ctrl up}
return

#IfWinActive