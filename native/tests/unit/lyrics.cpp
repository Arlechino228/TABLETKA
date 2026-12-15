#include "../../src/media/LyricsService.h"
#include <QCoreApplication>
int main(int argc,char** argv){
    QCoreApplication app(argc,argv);
    LyricsService l;
    l.parse("[offset:100]\n[00:02.30][00:04.300]B\n[00:01.1]A");
    if(!l.timed() || l.lines()!=QStringList{"A","B","B"} || l.line(.99)!=-1 ||
       l.line(1)!=0 || l.line(2.2)!=1 || l.line(4.2)!=2) return 1;
    l.parse("A\nB");
    if(l.timed() || l.lines().size()!=2 || l.line(1)!=-1) return 2;
}
