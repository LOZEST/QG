-- QG Sync : reçoit les liens qgsync:// envoyés par le site QG Prépa
-- et lance la synchro avec Calendrier et Rappels (script qgsync.js).

on qgScript()
	return (POSIX path of (path to me)) & "Contents/Resources/qgsync.js"
end qgScript

on open location theURL
	try
		set backURL to do shell script "/usr/bin/osascript -l JavaScript " & quoted form of qgScript() & " " & quoted form of theURL
		open location backURL
	on error errMsg
		display dialog "La synchro a échoué :" & return & errMsg buttons {"OK"} default button "OK" with title "QG Sync"
	end try
end open location

on run
	try
		set msg to do shell script "/usr/bin/osascript -l JavaScript " & quoted form of qgScript()
	on error errMsg
		set msg to "Problème : " & errMsg
	end try
	display dialog msg buttons {"OK"} default button "OK" with title "QG Sync"
end run
