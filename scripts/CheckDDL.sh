
# table=`grep "CREATE" DexSwapx.sql | grep -v TEMPORARY | grep TABLE | sed -e 's/CREATE TABLE //' -e 's/ .*//' -e  "s/^/\'/" -e "s/ /\'\ \'/g" -e "s/$/\'/" | tr '\n' ',' | sed -e 's/,$/);/' -e 's/^/(/'`
# trig=`grep "CREATE" DexSwapx.sql | grep " TRIGGER " | sed -e 's/CREATE TRIGGER //' -e 's/(.*//'`
# func=`grep "CREATE" DexSwapx.sql | grep " FUNCTION " | sed -e 's/CREATE FUNCTION //' -e 's/(.*//'`
# proc=`grep "CREATE" DexSwapx.sql | grep " PROCEDURE " | sed -e 's/CREATE PROCEDURE //' -e 's/(.*//'`
# view=`grep "CREATE" DexSwapx.sql | grep "  VIEW " | sed -e 's/CREATE VIEW //' -e 's/\(.*//'`
#
#DATABASE=DexSwapx
#DDL=DexSwapx.sql

#for i in TABLE TRIGGER FUNCTION PROCEDURE VIEW 
#for i in TABLE 
#do
#    val=`grep "CREATE " $DDL | grep -v TEMPORARY | grep " $i " | sed -e "s/CREATE $i //" -e 's/ .*//' -e  "s/^/\'/" -e "s/ /\'\ \'/g" -e "s/$/\'/" | tr '\n' ',' | sed -e 's/,$/);/' -e 's/^/(/'`
#    
#
#    if "$i" == "TABLE"; then
#        tbl="SELECT table_name FROM information_schema.tables WHERE table_schema="$DATABASE" and table_name in " $val
#    fi
#i#    elif obj_type == "views":
#        cursor.execute("SELECT table_name FROM information_schema.views WHERE table_schema='mydb'")
#    elif obj_type == "procedures":
#        cursor.execute("SELECT routine_name FROM information_schema.routines WHERE routine_schema='mydb' AND routine_type='PROCEDURE'")
#    elif obj_type == "functions":
#        cursor.execute("SELECT routine_name FROM information_schema.routines WHERE routine_schema='mydb' AND routine_type='FUNCTION'")
#    elif obj_type == "triggers":
#        cursor.execute("SELECT trigger_name FROM information_schema.triggers WHERE trigger_schema='mydb'")
#!/bin/bash
DATABASE="DexSwapx"
DDL="DexSwapx.sql"

for i in TABLE TRIGGER FUNCTION PROCEDURE VIEW
do
    val=$(grep "CREATE " "$DDL" | grep -v TEMPORARY | grep " $i " \
        | sed -e "s/CREATE $i //" -e 's/ .*//' \
              -e "s/^/'/" -e "s/ /' '/g" -e "s/$/'/" \
        | tr '\n' ',' \
        | sed -e 's/,$/);/' -e 's/^/(/')

    if [[ "$i" == "TABLE" ]]; then
        tbl="SELECT table_name FROM information_schema.tables 
             WHERE table_schema='${DATABASE}' 
               AND table_type='BASE TABLE' 
               AND table_name NOT IN ${val}"
    elif [[ "$i" == "VIEW" ]]; then
        view="SELECT table_name FROM information_schema.views 
             WHERE table_schema='${DATABASE}' 
               AND table_type='VIEW' 
               AND table_name NOT IN ${val}"
    elif [[ "$i" == "TRIGGER" ]]; then
        trig="SELECT trigger_name FROM information_schema.triggers 
             WHERE trigger_schema='${DATABASE}' 
               AND trigger_name NOT IN ${val}"
    elif [[ "$i" == "PROCEDURE" ]]; then
        sp="SELECT routine_name FROM information_schema.routines 
             WHERE routine_schema='${DATABASE}' 
               AND routine_type='PROCEDURE' 
               AND routine_name NOT IN ${val}"
    elif [[ "$i" == "FUNCTION" ]]; then
        fn="SELECT routine_name FROM information_schema.routines 
             WHERE routine_schema='${DATABASE}' 
               AND routine_type='FUNCTION' 
               AND routine_name NOT IN ${val}"
    fi

    echo "$tbl"
    echo
    echo "$view"
    echo
    echo "$trig"
    echo
    echo "$sp"
    echo
    echo "$fn"
done



